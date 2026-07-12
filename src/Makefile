SOURCES = parkind1.F90 \
	yomhook_dummy.F90 \
	yomlun_ifsaux.F90 \
	easy_netcdf.F90 \
	radiation_io.F90 \
	radiation_gauss_logbeta_skewness_r32.F90 \
	radiation_optimal_columns.F90 \
	radiation_cloud_cover.F90 \
	radiation_pdf_sampler.F90 \
	radiation_random_numbers.F90 \
	radiation_cloud_generator.F90 \
	generate_subcolumns.F90

OBJECTS := $(SOURCES:.F90=.o)

PROGRAM = generate_subcolumns

all: $(PROGRAM)

$(PROGRAM): $(OBJECTS)
	$(FC) $(LINK_FLAGS) $(OBJECTS) -o $(PROGRAM)

%.o: %.F90
	$(FC) $(BUILD_FLAGS) -c $<

radiation_gauss_logbeta_skewness_r32.o radiation_cloud_cover.o generate_subcolumns.o easy_netcdf.o yomlun_ifsaux.o radiation_pdf_sampler.o radiation_cloud_generator.o radiation_random_numbers.o radiation_cloud_generator.o : parkind1.o
radiation_io.o : yomlun_ifsaux.o
easy_netcdf.o radiation_cloud_generator.o : radiation_io.o
radiation_gauss_logbeta_skewness_r32.o radiation_cloud_cover.o radiation_pdf_sampler.o radiation_cloud_generator.o radiation_cloud_generator.o : yomhook_dummy.o
radiation_optimal_columns.o : radiation_gauss_logbeta_skewness_r32.o radiation_cloud_cover.o
radiation_pdf_sampler.o : easy_netcdf.o
radiation_cloud_generator.o : radiation_pdf_sampler.o
generate_subcolumns.o : radiation_optimal_columns.o easy_netcdf.o radiation_cloud_generator.o

clean:
	rm -f *.o *.mod $(PROGRAM)

.PHONY: all clean
