
## Overview

TradeLock facilitates secure business-to-business transactions by holding funds in escrow until predetermined conditions are met. The system supports multiple escrow states, dispute resolution, and automated payment release mechanisms.

## Key Features

- **Secure Escrow Management**: Funds are locked in smart contracts until conditions are satisfied
- **Multi-Party Support**: Buyers, suppliers, and optional arbitrators can participate
- **Dispute Resolution**: Built-in mechanisms for handling payment disputes
- **Automated Release**: Payments automatically release when conditions are met
- **Transparency**: All transactions are recorded on the blockchain for full transparency
- **Deadline Management**: Time-bound escrows with automatic handling of expired contracts

## Contract Architecture

### Core Functions

- **Create Escrow**: Initialize new escrow agreements between parties
- **Fund Escrow**: Buyers deposit STX tokens into escrow contracts
- **Release Payment**: Release funds to suppliers when conditions are met
- **Dispute Handling**: Manage disputes between buyers and suppliers
- **Cancel Escrow**: Cancel escrows under specific conditions
- **Emergency Actions**: Handle emergency situations and refunds

### Escrow States

1. **Created**: Initial state when escrow is established
2. **Funded**: Buyer has deposited required amount
3. **Active**: Escrow is active and awaiting completion
4. **Disputed**: A dispute has been raised by one party
5. **Completed**: Successfully completed, funds released to supplier
6. **Cancelled**: Escrow cancelled, funds returned to buyer
7. **Expired**: Escrow expired due to timeout

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Basic understanding of Clarity smart contracts
- Stacks wallet for testing

### Installation

```bash
git clone <repository-url>
cd TradeLock
clarinet check
```

### Testing

```bash
clarinet test
```

### Deployment

```bash
clarinet deploy
```

## Usage Examples

### Creating an Escrow

```clarity
(contract-call? .tradelock-escrow create-escrow 
    'SP2J6ZY48GV1EZ5V2V5RB9MP66SW86PYKKNRV9EJ7  ; supplier
    u1000000                                        ; amount (1 STX)
    u144                                           ; deadline (144 blocks)
    "Hardware delivery for Q4 order")              ; description
```

### Funding an Escrow

```clarity
(contract-call? .tradelock-escrow fund-escrow u1)  ; escrow-id
```

### Releasing Payment

```clarity
(contract-call? .tradelock-escrow release-payment u1)  ; escrow-id
```

## Security Features

- **Access Control**: Only authorized parties can perform specific actions
- **Fund Safety**: Funds are locked and can only be released through valid contract calls
- **Timeout Protection**: Automatic handling of expired escrows
- **Dispute Prevention**: Clear conditions and automated processes reduce disputes

## Project Structure

```
TradeLock/
├── contracts/
│   └── tradelock-escrow.clar     # Main escrow contract
├── tests/
│   └── tradelock-escrow_test.ts  # Contract tests
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── docs/                         # Documentation
│   ├── pr-description.md
│   ├── pr-title.txt
│   └── commit-message.txt
├── Clarinet.toml                 # Project configuration
├── package.json                  # Dependencies
└── README.md                     # This file
```

## Contributing

1. Fork the repository
2. Create a feature branch
3. Make your changes
4. Run tests: `clarinet test`
5. Submit a pull request

## License

This project is licensed under the MIT License.

## Support

For questions or support, please create an issue in the repository or contact the development team.