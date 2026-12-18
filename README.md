GWOBF-RDTS

Gradient Weight Optimized Bilateral Filtering for Raman Distributed Temperature Sensing

1. Overview

This repository provides a MATLAB implementation of the Gradient Weight Optimized Bilateral Filtering (GWOBF) algorithm for Raman Distributed Temperature Sensing (RDTS).

The algorithm combines spatial, intensity, and gradient weights to suppress signal noise while preserving temperature variation region (TVR) edges under low-SNR conditions.

2. Main Features

- Two-dimensional Raman signal filtering.
- Improved 5 × 5 Sobel gradient operator.
- Locally adaptive filtering parameters.
- Maximum local window size of 23 × 23.
- Filtering performance evaluation based on smoothness and edge preservation.

 3. Input Data
The input consists of two-dimensional normalized Raman intensity ratio matrices constructed from Stokes and anti-Stokes measurements.
Raw Stokes and anti-Stokes signals are stored separately in TXT format. Reference signals are required for ratio calculation.

4. How to Run

1. Install MATLAB.
2. Prepare the Stokes and anti-Stokes TXT files and reference data.
3. Set the data directory in `GWOBF_Main.m`.
4. Run `GWOBF_Main.m`.
The program performs Raman signal preprocessing, ratio calculation, GWOBF filtering, and filtering performance evaluation.
Temperature calibration and demodulation are not included.

5. Related Publication
X. Zhao, X. Lin, P. Chen, X. Dong, M. Wang, P. Zhu, W. Luo, and D. Sun,
"Temperature Accuracy Improvement of RDTS System Based on Gradient Weight Optimization Bilateral Filtering."   Submitted to *Optical Engineering*.

6. Contact
For further information, please contact the corresponding authors of the associated publication.
