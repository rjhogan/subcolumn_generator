# Edit the following to use a different compiler
# Fortran compiler
FC = gfortran
# Enable C preprocessor flags
CPPFLAGS = -cpp
# Fortran compiler flags, either with optimization...
FCFLAGS = -Wall -g -O2
# Or without optimization and with debugging
#FCFLAGS = -Wall -g -O0 -fcheck=bounds -finit-real=snan -ffpe-trap=invalid,zero,overflow -fbacktrace

# Use the nf-config utility, if available, to set the NETCDF_INCLUDE
# and NETCDF_LIB flags
HAVE_NFCONFIG := $(shell nf-config --version 2> /dev/null)
ifdef HAVE_NFCONFIG
$(info *** Using nf-config to obtain NetCDF flags)
NETCDF_INCLUDE = $(shell nf-config --fflags)
NETCDF_LIB     = $(shell nf-config --flibs)
ifeq ($(shell nf-config --has-nc4),yes)
NETCDF4        = 1
endif
else
$(error *** nf-config not found)
endif

# If netCDF4 is enabled then the output file uses compression 
ifdef NETCDF4
$(info *** Building with NetCDF4/HDF5 support)
CPPFLAGS += -DNC_NETCDF4
endif

# Make these variables available when building in the src directory
export FC
export BUILD_FLAGS = $(CPPFLAGS) $(FCFLAGS) $(NETCDF_INCLUDE)
export LINK_FLAGS  = $(FCFLAGS) $(NETCDF_LIB)

# Program name
PROGRAM = generate_subcolumns

# "make test" will use the ecRad input file era5slice.nc
TESTFILEBASE = era5slice

# "make" builds the executable in the src directory
all: $(PROGRAM)
$(PROGRAM):
	cd src && $(MAKE)

# "make test" runs the program using both the Optimal Columns and
# Stochastic Columns schemes
test: test_oc test_sc

# Run the Optimal Columns scheme with 2-7 cloudy subcolumns
test_oc: $(PROGRAM)
	src/$(PROGRAM) optimal 2 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal2.nc
	src/$(PROGRAM) optimal 3 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal3.nc
	src/$(PROGRAM) optimal 4 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal4.nc
	src/$(PROGRAM) optimal 5 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal5.nc
	src/$(PROGRAM) optimal 6 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal6.nc
	src/$(PROGRAM) optimal 7 $(TESTFILEBASE).nc $(TESTFILEBASE)_optimal7.nc

# Run the Stochastic Columns scheme with 100 and 1000 cloudy subcolumns
test_sc: $(PROGRAM)
	src/$(PROGRAM) stochastic 100 $(TESTFILEBASE).nc $(TESTFILEBASE)_stochastic100.nc
	src/$(PROGRAM) stochastic 1000 $(TESTFILEBASE).nc $(TESTFILEBASE)_stochastic1000.nc

# "make clean" cleans up the build files and the test outputs
clean: clean_code clean_test

clean_code:
	cd src && $(MAKE) clean

clean_test:
	rm -f $(TESTFILEBASE)_optimal*.nc $(TESTFILEBASE)_stochastic*.nc

.PHONY: all $(PROGRAM) test clean
