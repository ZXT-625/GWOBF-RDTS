GWOBF-RDTS
Gradient Weight Optimized Bilateral Filtering for Raman Distributed Temperature Sensing

Overview
This repository provides a MATLAB implementation of the Gradient Weight Optimized Bilateral Filtering (GWOBF) method for Raman Distributed Temperature Sensing (RDTS). The method is designed to reduce fluctuations in Raman-derived signals while preserving the edges of temperature variation regions (TVRs) under low signal-to-noise ratio conditions.
The implementation processes a two-dimensional matrix formed from consecutively acquired normalized Raman intensity-ratio profiles. Spatial proximity, intensity similarity, and gradient consistency are incorporated into the local filtering weights. An improved 5 × 5 Sobel operator is used to estimate spatial and temporal gradient information.
Main Features
	Two-dimensional processing of consecutively acquired Raman signal profiles.
	Bilateral filtering using spatial, intensity, and gradient-related weights.
	Improved 5 × 5 Sobel gradient extraction in the spatial and acquisition-time directions.
	Locally adaptive selection of filtering parameters based on local signal statistics.
	Local neighborhood filtering with a maximum neighborhood size of 23 × 23.
	Optional calculation of smoothness, edge-preservation, and combined evaluation scores.
	Output of filtered Raman intensity-ratio matrices.
Experimental Data and Input Format
The original experimental measurements are stored as text files. Stokes and anti-Stokes signals are stored separately and are paired by acquisition index. The expected file naming pattern is:
s_data_0.txt, s_data_1.txt, ...
as_data_0.txt, as_data_1.txt, ...
Each file is expected to contain a one-dimensional sequence of sampled signal values. The number of available acquisition pairs may differ between experimental conditions. The reference Stokes and anti-Stokes files acquired at the reference temperature are also required when the main script calculates the normalized Raman intensity ratio.
Before running the script, organize the experimental data into condition-specific folders and update the data-directory settings and condition list in the MATLAB script. Do not use machine-specific absolute paths in a public release.
Processing Workflow
Load the reference Stokes and anti-Stokes signals.
Load paired Stokes and anti-Stokes measurements for each experimental condition.
Apply the configured preprocessing steps, such as DC-offset removal and removal of designated dispersion-affected samples, where applicable.
Calculate the normalized Raman intensity ratio using the sample and reference channels.
Stack consecutive ratio profiles into a two-dimensional matrix. Rows represent acquisition frames and columns represent spatial sampling positions.
Apply the two-dimensional adaptive GWOBF filter to the matrix.
Optionally calculate filtering evaluation scores and save the filtered matrix and evaluation results.
GWOBF Parameter Settings
The associated manuscript describes local adaptation of the spatial, intensity, and gradient smoothing parameters using statistics calculated within a local neighborhood. The reported parameter ranges are summarized below. These values should be checked against the final released MATLAB implementation before publication.
Parameter	Range reported in the manuscript	Role
σs	3–21	Controls spatial-distance weighting.
σr	0.01–0.3	Controls intensity-similarity weighting.
σg	0.01–0.3	Controls gradient-consistency weighting.
Maximum neighborhood	23 × 23	Defines the maximum local filtering neighborhood.

The manuscript reports local-statistics normalization thresholds of 1 × 10⁻⁶ and 5 × 10⁻³. The actual values used by the code should be documented in the corresponding configuration section.
How to Run
1.	Install MATLAB with the functions/toolboxes required by the released implementation.
2.	Download or clone this repository.
3.	Prepare the paired Stokes and anti-Stokes text files and the reference files.
4.	Set the data directory, experimental condition folders, and preprocessing options in GWOBF_Main.m.
5.	Run GWOBF_Main.m from MATLAB.
6.	Check the generated filtered matrices, figures, and optional evaluation scores.
Filtering Performance Evaluation
The repository may include supplementary evaluation measures based on signal smoothness and gradient preservation. The smoothness score estimates the reduction in signal fluctuation, while the edge-preservation score compares gradient features before and after filtering. A weighted combined score may also be reported.
These scores are algorithmic comparison measures. They are not equivalent to calibrated temperature accuracy, and they should not be interpreted as an independent measurement of the physical temperature error.
Experimental Configuration in the Associated Study
Item	Reported configuration
Sensing fiber	2.3 km multimode sensing fiber
Sampling rate	250 MSPS
Accumulations per frame	5000
Standard experimental condition	60 °C target temperature, 40 ns pulse width, 14 m TVR
Pulse-width tests	10 ns and 70 ns at a target temperature of 60 °C
Temperature tests	40 °C, 50 °C, 60 °C, 70 °C, and 80 °C at 40 ns pulse width

Scope and Limitations
This repository focuses on Raman signal preprocessing, normalized ratio-matrix construction, GWOBF filtering, and optional filtering-performance evaluation. Temperature calibration and temperature demodulation routines, instrument-control software, and unrelated laboratory debugging scripts are not included.
The repository does not necessarily contain all raw experimental data used in the manuscript. Data availability should be described separately and linked to the relevant dataset record, if one is publicly archived.
Related Publication
X. Zhao, X. Lin, P. Chen, X. Dong, M. Wang, P. Zhu, W. Luo, and D. Sun, “Temperature Accuracy Improvement of RDTS System Based on Gradient Weight Optimization Bilateral Filtering,” submitted to Optical Engineering.
Contact
For questions about the algorithm and implementation, please contact the corresponding author(s) listed in the associated publication.
