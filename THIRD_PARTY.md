# What comes from others

| Item | Source | Terms |
| --- | --- | --- |
| ADAPT HLS functions in `adapt_front_end/hls/afe.cpp` and `adapt_island_detection/hls/isl.cpp` | Sudvarg et al., "HLS Taking Flight", ACM CF '24, [doi 10.1145/3649153.3649209](https://doi.org/10.1145/3649153.3649209). Code: [adapt_fpga](https://github.com/McKelvey-Engineering-CSE/adapt_fpga/tree/computing-frontiers-2024) | MIT, as stated in the authors' README. Their files used here are in each block's `paper/` folder |
| CloudSatNet trained weights | [qonnx_model_zoo](https://github.com/fastmachinelearning/qonnx_model_zoo/tree/main/models/CloudSatNet), trained by Y. Umuroglu (NTNU). Network: Pitonak et al. 2022, [doi 10.3390/rs14133180](https://doi.org/10.3390/rs14133180) | No licence given, so **not copied here**. `get_model.py` downloads it and checks its SHA-256 |
| Cloud test image | Landsat 7 scene `RGB.byte.tif` from [rasterio](https://github.com/rasterio/rasterio) | Only derived activations are included |
| ESPERTA equations and coefficients | Alberti et al. 2017, [doi 10.3847/1538-4357/aa5cb8](https://doi.org/10.3847/1538-4357/aa5cb8); Laurenza et al. 2018, [doi 10.3847/1538-4357/aab712](https://doi.org/10.3847/1538-4357/aab712) | Published values, cited |
| Centroiding block definition | Panousopoulos et al. 2024, J. Real-Time Image Processing 21:16, [doi 10.1007/s11554-023-01391-8](https://doi.org/10.1007/s11554-023-01391-8), and Panousopoulos' NTUA thesis (2022) | Written from their description; no code copied |
| ESPERTA hardware reference | Antunes et al. 2026, [arXiv 2603.14091](https://arxiv.org/abs/2603.14091) | Written from the paper; no code copied |
| DSP48E1 simulation model | AMD, part of Vivado | **Not copied here**. `prepare.py` makes a local copy from your own installation |

Everything else was written for this tesina, with AI assistance.
