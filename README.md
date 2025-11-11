# Monsoon-Leaf-Blight-Risk-Index

## Overview

The Monsoon-Leaf-Blight-Risk-Index is a parametric insurance platform built on the Stacks blockchain using Clarity smart contracts. This system provides automated coverage for agricultural leaf blight risk driven by monsoon rainfall intensity, canopy wetness, and nighttime temperatures.

## Description

Parametric cover for leaf blight risk driven by monsoon rainfall intensity, canopy wetness, and nighttime temperatures. The system monitors environmental conditions that contribute to fungal pathogen proliferation and triggers automated payouts when infection pressure exceeds predefined thresholds.

## System Architecture

The platform consists of three interconnected smart contracts:

### 1. Canopy Wetness Oracle
Calculates leaf wetness duration based on multiple environmental factors:
- Humidity levels
- Rainfall intensity and duration
- Wind speed and patterns

This oracle serves as the foundational data source for assessing moisture conditions conducive to pathogen growth.

### 2. Blight Phenology Overlay
Tracks and correlates pathogen life-cycle stages with crop growth stages:
- Maps infection windows to vulnerable crop phases
- Monitors pathogen development stages
- Aligns environmental risks with crop susceptibility periods

### 3. Severity Payouts
Manages the insurance mechanism with tiered payout structure:
- Defines infection pressure thresholds
- Calculates risk severity levels
- Executes automated payouts when conditions exceed thresholds
- Ensures fair and transparent claim settlements

## Features

- **Automated Risk Assessment**: Real-time monitoring of environmental conditions
- **Transparent Parametric Triggers**: Clear, verifiable conditions for payouts
- **Tiered Payout System**: Proportional compensation based on risk severity
- **Blockchain-Based Security**: Immutable record-keeping and tamper-proof execution
- **No Claim Filing Required**: Automatic payout execution when conditions are met

## Technical Stack

- **Blockchain**: Stacks
- **Smart Contract Language**: Clarity
- **Development Framework**: Clarinet

## Use Cases

- **Smallholder Farmers**: Protection against crop losses from leaf blight
- **Agricultural Cooperatives**: Group insurance coverage for members
- **Agribusinesses**: Risk management for large-scale operations
- **Microinsurance Providers**: Automated, low-cost insurance products

## Getting Started

### Prerequisites

- Clarinet CLI installed
- Node.js and npm
- Git

### Installation

```bash
git clone <repository-url>
cd Monsoon-Leaf-Blight-Risk-Index
npm install
```

### Running Tests

```bash
clarinet test
```

### Contract Deployment

```bash
clarinet check
clarinet deploy
```

## Contract Structure

```
contracts/
├── canopy-wetness-oracle.clar
├── blight-phenology-overlay.clar
└── severity-payouts.clar
```

## Development Workflow

1. Main branch contains initialization files and documentation
2. Development branch contains all contract implementations
3. All contracts pass `clarinet check` validation
4. Comprehensive testing before deployment

## Security Considerations

- All contracts are independently auditable
- No cross-contract dependencies to minimize attack surface
- Parametric triggers based on objective, verifiable data
- Immutable payout logic ensures fairness

## Contributing

Contributions are welcome! Please follow the standard fork-and-pull request workflow.

## License

MIT License

## Contact

For questions or support, please open an issue in the repository.

## Acknowledgments

Built for agricultural communities vulnerable to monsoon-driven leaf blight diseases.
