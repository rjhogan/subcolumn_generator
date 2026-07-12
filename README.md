# Cloudy subcolumn generator for solar radiance models

This document last updated 12 July 2026

Robin Hogan <r.j.hogan@ecmwf.int>

## OVERVIEW

This package demonstrates the Optimal Columns algorithm of Hogan and
Scheck (2026, in review) that takes as input model profiles of cloud
(cloud fraction, layer optical depth, the fractional standard
deviation of subgrid horizontal cloud structure, and the overlap
parameter between adjacent layers), and outputs a small number of
subcolumns that when used in a solar radiance model are able to
optimally capture the effect of subgrid cloud structure and
overlap. The Stochastic Columns algorithm used in the paper to perform
reference calculations is also included; this is the same McICA
algorithm as described by [Hogan and Bozzo
(2018)](https://doi.org/10.1029/2018MS001364) and indeed copies the
code from the [ECMWF radiation scheme,
ecRad](https://confluence.ecmwf.int/display/ECRAD).

## HOW TO USE

You need a Linux/Unix environment with a Fortran compiler and the
netCDF library installed. If you have `gfortran` then type

    make

to create the executable `src/generate_subcolumns`. If you have a
different compiler then edit the top-level `Makefile` accordingly. To
then test the build, type

    make test

This uses an [ecRad test
scene](https://confluence.ecmwf.int/spaces/ECRAD/pages/177477667/ecRad+practical)
in the `era5slice.nc` file taken from the `practical` directory of the
[ecRad GitHub respository](https://github.com/ecmwf-ifs/ecrad). It
produces files named `era5slice_optimalX.nc` and
`era5slice_stochasticX.nc`, where `X` indicates how many subcolumns
were generated: between 2 and 7 for the Optimal Columns scheme, and
100 and 100 for the Stochastic Columns scheme.

You can easily run the code yourself with, for example

    src/generate_subcolumns optimal 3 era5slice.nc era5slice_optimal3.nc
    src/generate_subcolumns stochastic 100 era5slice.nc era5slice_stochastic100.nc

The output netCDF files contain

 - `cloud_cover`: Cloud cover computed using the rules of exponential-random overlap
 - `in_cloud_mean_layer_optical_depth`: Computed from the input cloud water content and effective radius assuming geometric optics
 - `subcolumn_fraction`: Area fraction of each subcolumn, summing to the cloud cover
 - `subcolumn_layer_optical_depth`: The optical depth of each layer of each subcolumn.

Within the `src` directory, the top-level program is in the
`generate_subcolumns.F90` file. The Optimal Columns algorithm is
in `radiation_optimal_columns.F90`; it assumes the logarithm of
total-column optical depth in the cloudy part of the gridbox to be
distributed as a Beta distribution with a skewness of -0.4, which is
approximated using Gaussian quadrature using nodes and weights in
`radiation_gauss_logbeta_skewness_r32.F90`.

## LICENCE

Copyright (C) 2026- ECMWF.

This software is licensed under the terms of the Apache Licence
Version 2.0 which can be obtained at
http://www.apache.org/licenses/LICENSE-2.0, and in the file `LICENSE`
in this package.

In applying this licence, ECMWF does not waive the privileges and immunities
granted to it by virtue of its status as an intergovernmental organisation
nor does it submit to any jurisdiction.

Copyright statements are given in the file `NOTICE`.
