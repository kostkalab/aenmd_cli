ARG BIOCONDUCTOR_IMAGE=bioconductor/bioconductor_docker:RELEASE_3_24-r-4.6.2
FROM ${BIOCONDUCTOR_IMAGE}

ARG aenmd_pack=aenmd_0.4.0.tar.gz
ARG aenmd_dat_pack=aenmd.data.ensdb.v105_0.3.2.tar.gz
ARG AENMD_DATA_REF=1d6498128a607180945f1b3ebbefe4098b5ff1cf

#- install R dependencies
RUN R -e 'BiocManager::install("dplyr")'    	 			        && \
    R -e 'BiocManager::install("GenomicRanges")' 	 		        && \
    R -e 'BiocManager::install("Biostrings")' 	 		            && \
    R -e 'BiocManager::install("triebeard")' 	 		            && \
    R -e 'BiocManager::install("future")' 	 		                && \
    R -e 'BiocManager::install("GenomeInfoDb")' 	 		        && \
    R -e 'BiocManager::install("janitor")' 	 		                && \
    R -e 'BiocManager::install("BiocFileCache", ask = FALSE, update = FALSE)' && \
    R -e 'BiocManager::install("pbapply")' 	 		                && \
    R -e 'BiocManager::install("purrr")' 	 		                && \
    R -e 'BiocManager::install("R.utils")' 	 		                && \
    R -e 'BiocManager::install("VariantAnnotation")' 	 		    && \
    R -e 'BiocManager::install("vcfR")' 	 		                && \
    R -e 'BiocManager::install("BSgenome.Hsapiens.UCSC.hg38")' 	 	&& \
    R -e 'BiocManager::install("BSgenome.Hsapiens.NCBI.GRCh38")' 	&& \
    R -e 'BiocManager::install("BSgenome.Hsapiens.UCSC.hg19")'

#- get local files
RUN mkdir -p /aenmd/dat
RUN mkdir -p /aenmd/src
COPY ./dat/$aenmd_pack     /aenmd/dat
COPY ./dat/$aenmd_dat_pack /aenmd/dat
COPY ./src/aenmd_cli.R     /aenmd/src

#-  install aenmd
RUN R -e 'BiocManager::install("here")'                     && \
    R -e 'BiocManager::install("AnnotationFilter")'         && \
    R -e 'BiocManager::install("argparse")'                 && \
    R CMD INSTALL "/aenmd/dat/$aenmd_dat_pack"             && \
    R CMD INSTALL "/aenmd/dat/$aenmd_pack"                 && \
    rm "/aenmd/dat/$aenmd_dat_pack" "/aenmd/dat/$aenmd_pack"

# Install the GENCODE providers from a pinned aenmd_data revision.
RUN set -eu; \
    archive=/aenmd/dat/aenmd_data.tar.gz; \
    source_dir="aenmd_data-${AENMD_DATA_REF}"; \
    Rscript --vanilla -e 'options(timeout = 600); download.file(paste0("https://codeload.github.com/kostkalab/aenmd_data/tar.gz/", Sys.getenv("AENMD_DATA_REF")), commandArgs(TRUE)[1L], mode = "wb")' "$archive"; \
    tar -xzf "$archive" -C /aenmd/dat \
        "$source_dir/aenmd.data.gencode.v50" \
        "$source_dir/aenmd.data.gencode.m33.grcm39" \
        "$source_dir/aenmd.data.gencode.m39"; \
    R CMD INSTALL \
        "/aenmd/dat/$source_dir/aenmd.data.gencode.v50" \
        "/aenmd/dat/$source_dir/aenmd.data.gencode.m33.grcm39" \
        "/aenmd/dat/$source_dir/aenmd.data.gencode.m39"; \
    rm -rf "$archive" "/aenmd/dat/$source_dir"

#- clean-up
RUN apt-get clean               && \
    apt-get autoremove -y       && \
    apt-get autoclean -y        && \
    rm -rf /var/lib/apt/lists/*

#- switch to non-root user
RUN groupadd -g 10013 aenmd && \
    useradd -m -u 10017 -g aenmd aenmd && \
    chown -R aenmd:aenmd /aenmd
USER aenmd:aenmd

ENTRYPOINT ["/aenmd/src/aenmd_cli.R"]

