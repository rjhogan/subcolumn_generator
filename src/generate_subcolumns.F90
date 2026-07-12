! generate_subcolumns.F90 - Demonstrate generation of subcolumns for solar radiance models
!
! (C) Copyright 2026- ECMWF.
!
! This software is licensed under the terms of the Apache Licence Version 2.0
! which can be obtained at http://www.apache.org/licenses/LICENSE-2.0.
!
! In applying this licence, ECMWF does not waive the privileges and immunities
! granted to it by virtue of its status as an intergovernmental organisation
! nor does it submit to any jurisdiction.
!
! Author:  Robin Hogan
! Email:   r.j.hogan@ecmwf.int
!
! This program takes as input atmospheric columns in the form of an
! ecRad input netCDF file, and outputs subcolumns of layer optical
! depth using either the Optimal Columns algorithm described by Hogan
! & Scheck (2026), or the Stochastic Columns algorithm which is
! basically the McICA scheme from Hogan & Bozzo (2018). The subcolumns
! are then suitable for use in a solar radiance model, where subgrid
! structure is treated by computing the radiance as the weighted
! average of radiance calculations performed on a number of
! subcolumns, each with different cloud profiles. Note that in this
! demonstration we do not use true optical properties but rather
! assume the wavelength is short enough that the geometric optics
! approximation applies in order that optical depth can be calculated
! from water content and effective radius.
!
! The program is called with  
!   generate_subcolumns <scheme> <num_of_cloudy_subcolumns> <in_file.nc> <out_file.nc>
! where <scheme> is "optimal" or "stochastic"
!

program generate_subcolumns
  
  use parkind1,                  only : jprb, jpim
  use radiation_optimal_columns, only: optimal_columns
  use radiation_cloud_cover,     only : IOverlapExponentialRandom
  use radiation_cloud_generator, only : cloud_generator
  use radiation_pdf_sampler,     only : pdf_sampler_type
  use easy_netcdf,               only : netcdf_file
  
  implicit none

  ! Codes for the two available subcolumn schemes
  enum, bind(c)
    enumerator ISchemeOptimalColumns
    enumerator ISchemeStochasticColumns
  end enum

  ! Number of spectral intervals
  integer(jpim), parameter :: nspec = 1

  ! Cloud fractions below this are treated as zero
  real(jprb),    parameter :: cloud_fraction_threshold = 1.0e-6_jprb

  ! Inputs from NetCDF file
  
  ! Mixing ratios of cloud liquid and ice in kg/kg (nlay,ncol)
  real(jprb), allocatable :: q_liquid(:,:), q_ice(:,:)
  ! Effective radius of liquid and ice in metres (nlay,ncol)
  real(jprb), allocatable :: re_liquid(:,:), re_ice(:,:)
  ! Half-level pressure in Pa (nlay+1,ncol)
  real(jprb), allocatable :: pressure_hl(:,:)
  ! Cloud fraction (nlay,ncol)
  real(jprb), allocatable :: cloud_fraction(:,:)
  ! Cloud vertical overlap parameter at layer interfaces (nlay-1,ncol)
  real(jprb), allocatable :: overlap_param(:,:)
  ! Fractional standard deviation of in-cloud horizontal heterogeneities (nlay,ncol)
  real(jprb), allocatable :: fsd(:,:)

  ! Derived from inputs

  ! Layer mass in kg/m2 (nlay)
  real(jprb), allocatable :: layer_mass(:)
  ! In-cloud-mean layer spectral optical depth (nspec,nlay)
  real(jprb), allocatable :: layer_od(:,:)

  ! Outputs from subcolumn scheme for a single input column
  
  ! Weight, or area fraction, of each subcolumn (nsub)
  real(jprb), allocatable :: weight_subcol(:)
  ! Optical depth of each layer and each subcolumn (nspec,nlay,nsub)
  real(jprb), allocatable :: layer_od_subcol(:,:,:)
  ! Optical depth scaling from Stochastic Columns scheme; note the
  ! opposite ordering compared to the Optimal Columns scheme
  ! (nsub,nlay)
  real(jprb), allocatable :: od_scaling(:,:)
  real(jprb) :: cloud_cover
  ! Analytically derived fractional standard deviation of the total
  ! optical depth of the cloud-covered fraction of the gridbox
  ! (Optimal Columns scheme only)
  real(jprb) :: cloudy_fsd_od(nspec)

  ! Other variables

  ! Object for sampling from a gamma (or lognormal) distribution
  type(pdf_sampler_type) :: pdf_sampler

  ! Number of layers and columns
  integer(jpim) :: nlay, ncol

  ! Loop indices: layers, columns, subcolumns
  integer(jpim) :: jlay, jcol, jsub

  ! Status of command-line queries
  integer(jpim) :: istatus
  
  ! Subcolumn scheme: either ISchemeOptimalColumns or ISchemeStochasticColumns
  integer(jpim) :: ischeme

  ! Number of subcolumns
  integer(jpim) :: nsub

  ! Command-line string
  character(len=64) :: buffer

  ! Input and output file names
  character(len=512) :: in_file_name, out_file_name

  ! Input and output files
  type(netcdf_file) :: in_file, out_file

 ! Check program called with correct number of arguments
  if (command_argument_count() < 4) then
    write(*,'(a)') 'Usage: generate_subcolumns <scheme> <num_of_cloudy_subcolumns> <in_file.nc> <out_file.nc>'
    write(*,'(a)') '  where <scheme> is "optimal" or "stochastic"'
    stop
  end if

  ! First argument: "optimal" or "stochastic"
  call get_command_argument(1, buffer, status=istatus)
  if (istatus /= 0) then
    write(*,'(a)') 'Error: failed to read scheme as a string of length < 64'
    stop
  end if
  if (trim(buffer) == 'optimal') then
    ischeme = ISchemeOptimalColumns
  else if (trim(buffer) == 'stochastic') then
    ischeme = ISchemeStochasticColumns
  else
    write(*,'(a,a,a)') 'Error: subcolumn scheme "', trim(buffer), &
         &  '" not understood, must be "optimal" or "stochastic"'
    stop
  end if

  ! Second argument: number of cloudy subcolumns
  call get_command_argument(2, buffer, status=istatus)
  if (istatus /= 0) then
    write(*,'(a)') 'Error: failed to read num_of_cloudy_subcolumns as a string of length < 64'
    stop
  end if
  read(buffer,'(i5)') nsub
  if (ischeme == ISchemeOptimalColumns) then
    if (nsub < 1 .or. nsub > 7) then
      write(*,'(a)') 'Error: number of cloudy optimal subcolumns must be in the range 1-7'
      stop
    end if
  end if

  ! Third argument: input file name
  call get_command_argument(3, in_file_name, status=istatus)
  if (istatus /= 0) then
    write(*,'(a)') 'Error: failed to read in_file_name as a string of length < 512'
    stop
  end if

  ! Fourth argument: output file name
  call get_command_argument(4, out_file_name, status=istatus)
  if (istatus /= 0) then
    write(*,'(a)') 'Error: failed to read out_file_name as a string of length < 512'
    stop
  end if

  ! Report what's going on
  if (ischeme == ISchemeOptimalColumns) then
    write(*,'(a,i0,a)') 'Generating ', nsub, ' subcolumns using Optimal Columns algorithm'
  else if (ischeme == ISchemeStochasticColumns) then
    write(*,'(a,i0,a)') 'Generating ', nsub, ' subcolumns using Stochastic Columns algorithm'
  end if

  ! Read relevant variables from input file
  call in_file%open(trim(in_file_name), iverbose=2)

  call in_file%get('pressure_hl',pressure_hl)
  call in_file%get('cloud_fraction',cloud_fraction)

  nlay = size(cloud_fraction,1)
  ncol = size(cloud_fraction,2)

  if (in_file%exists('fractional_std')) then
    call in_file%get('fractional_std',fsd);
  else
    allocate(fsd(nlay,ncol))
    fsd = 1.0_jprb
  end if
  
  call in_file%get('overlap_param',overlap_param)
  call in_file%get('q_liquid',q_liquid)
  call in_file%get('q_ice',q_ice)
  call in_file%get('re_liquid',re_liquid)
  call in_file%get('re_ice',re_ice)

  call in_file%close()

  ! Stochastic Columns scheme generates random numbers and samples
  ! from a gamma distribution: load cumulative distribution function
  if (ischeme == ISchemeStochasticColumns) then
    call pdf_sampler%setup('mcica_gamma.nc', iverbose=2)
  end if

  ! Create output file
  call out_file%create(trim(out_file_name), iverbose=2, is_hdf5_file=.true.)

  ! Global attributes
  if (ischeme == ISchemeOptimalColumns) then
    call out_file%put_global_attributes( &
         &  title_str='Subcolumn layer optical depth generated by Optimal Columns algorithm')
  else
    call out_file%put_global_attributes( &
         &  title_str='Subcolumn layer optical depth generated by Stochastic Columns algorithm')
  end if
  if (ischeme == ISchemeOptimalColumns) then
    call out_file%put_global_attribute('subcolumn_scheme','optimal')
  else
    call out_file%put_global_attribute('subcolumn_scheme','stochastic')
  end if

  ! Define dimensions
  call out_file%define_dimension('column', ncol)
  call out_file%define_dimension('cloudy_subcolumn', nsub)
  call out_file%define_dimension('level', nlay)

  ! Define variables
  call out_file%define_variable('cloud_cover', dim1_name='column', &
       &  long_name='Cloud cover', units_str='1', &
       &  comment_str='This variable is computed from the rules of exponential-random overlap.')
  call out_file%define_variable('in_cloud_mean_layer_optical_depth', &
       &  dim2_name='column', dim1_name='level', &
       &  long_name='In-cloud mean layer optical depth', &
       &  units_str='1', &
       &  comment_str='This variable is computed from the cloud liquid/ice water mixing ratio and effective radius assuming the geometric optics approximation.')
  if (ischeme == ISchemeOptimalColumns) then
    call out_file%define_variable('cloud_optical_depth_fractional_std', &
         &  dim1_name='column', &
         &  long_name='Fractional standard deviation of optical depth of cloud-covered part of gridbox', &
         &  units_str='1', &
         &  comment_str='This variable is computed analytically using the Optimal Columns algorithm.')
  end if
  call out_file%define_variable('subcolumn_fraction', &
       &  dim2_name='column', dim1_name='cloudy_subcolumn', &
       &  long_name='Cloudy subcolumn fraction', units_str='1', &
       &  comment_str='The elements of this variable sum to cloud_cover, so the presence of ' &
       &  // 'an additional clear subcolumn is assumed with a fraction of (1-cloud_cover).');
  call out_file%define_variable('subcolumn_layer_optical_depth',dim3_name='column', &
       &  dim2_name='cloudy_subcolumn', dim1_name='level', &
       &  long_name='Subcolumn layer optical depth', units_str='1', &
       &  deflate_level=4, shuffle=.true.)

  ! Allocate variables output from the subcolumn schemes
  allocate(layer_od(nspec,nlay))
  allocate(weight_subcol(nsub))
  allocate(layer_od_subcol(nspec,nlay,nsub))
  allocate(layer_mass(nlay))

  if (ischeme == ISchemeStochasticColumns) then
    allocate(od_scaling(nsub,nlay))
  end if

  ! Loop over columns in the input file
  do jcol = 1,ncol
    ! Calculate the layer mass in kg/m2 from the difference in
    ! half-level pressure across it
    layer_mass(:) = (pressure_hl(2:nlay+1,jcol)-pressure_hl(1:nlay,jcol)) / 9.80665_jprb
    ! Compute the in-cloud-mean layer optical depth in the geometric
    ! optics approximation, where 1000.0 and 917 kg/m3 are the
    ! densities of liquid water and solid ice, respectively...
    layer_od(1,:) = 1.5_jprb * (q_liquid(:,jcol)/(1000.0_jprb*re_liquid(:,jcol)) &
         &                      + q_ice(:,jcol)/(917.0_jprb*re_ice(:,jcol))) &
         &        * layer_mass / max(cloud_fraction_threshold, cloud_fraction(:,jcol))
    ! ...and set the optical depth to zero if the cloud fraction is
    ! too low
    where(cloud_fraction(:,jcol) < cloud_fraction_threshold)
      layer_od(1,:) = 0.0_jprb
    end where

    ! Call one of the subcolumn schemes
    if (ischeme == ISchemeOptimalColumns) then
      ! Optimal Columns
      call optimal_columns(nspec, nsub, nlay, cloud_fraction_threshold, &
           &  cloud_fraction(:,jcol), overlap_param(:,jcol), fsd(:,jcol), layer_od, &
           &  weight_subcol, layer_od_subcol, cloud_cover, &
           &  cloudy_fsd_od=cloudy_fsd_od)
    else
      ! Stochastic Columns: note that the seed for the random number
      ! generator is taken to be the column number, jcol
      call cloud_generator(nsub, nlay, IOverlapExponentialRandom, jcol, &
           &  cloud_fraction_threshold, cloud_fraction(:,jcol), overlap_param(:,jcol), &
           &  0.5_jprb, fsd(:,jcol), pdf_sampler, od_scaling, cloud_cover)
      ! The output is in the form of an optical depth scaling that
      ! must be multiplied by the in-cloud-mean layer optical depth to
      ! get the subcolumn value
      do jsub = 1,nsub
        do jlay = 1,nlay
          layer_od_subcol(1,jlay,jsub) = layer_od(1,jlay) * od_scaling(jsub,jlay)
        end do
        ! Each subcolumn in the stochastic case is weighted equally
        weight_subcol(jsub) = cloud_cover / nsub
      end do
    end if
    
    ! Write column "jcol" to the output file of all the relevant variables
    call out_file%put('cloud_cover', cloud_cover, jcol)
    if (ischeme == ISchemeOptimalColumns) then
      call out_file%put('cloud_optical_depth_fractional_std', cloudy_fsd_od, jcol)
    end if
    call out_file%put('subcolumn_fraction', weight_subcol, jcol)
    call out_file%put('in_cloud_mean_layer_optical_depth', layer_od(1,:), jcol)
    call out_file%put('subcolumn_layer_optical_depth', layer_od_subcol(1,:,:), jcol)

  end do ! loop over column

  call out_file%close()

end program generate_subcolumns
