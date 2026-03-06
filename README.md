## Overview

LeaseX revolutionizes land leasing by providing a trustless escrow system where rent payments are held securely and released based on predefined milestones. This ensures both parties meet their obligations before funds are transferred.

## Key Features

### 🔒 Secure Escrow Management
- Rent payments held in smart contract escrow
- Automated milestone-based releases
- Multi-signature approval system

### 📋 Milestone System
- Customizable milestone definitions
- Property inspection checkpoints
- Maintenance completion tracking
- Lease agreement compliance verification

### 💰 Payment Management
- STX token-based rent payments
- Automated payment scheduling
- Late payment penalties
- Security deposit handling

### 🏠 Property Management
- Unique property registration
- Landlord verification system
- Tenant application and approval
- Lease term management

## How It Works

1. **Property Registration**: Landlords register their properties with details and set lease terms
2. **Tenant Application**: Tenants apply for properties and deposit first month's rent + security deposit
3. **Milestone Setup**: Define inspection points, maintenance requirements, and compliance checks
4. **Payment Escrow**: Monthly rent is held in escrow until milestones are met
5. **Milestone Verification**: Both parties or authorized inspectors verify milestone completion
6. **Automatic Release**: Funds are released to landlord upon successful milestone completion

## Smart Contract Architecture

### Core Data Structures

- **Properties**: Property details, ownership, and lease terms
- **Leases**: Active lease agreements between landlords and tenants
- **Milestones**: Verification checkpoints for each lease period
- **Escrow Accounts**: Secure holding of rent payments
- **Payment History**: Complete transaction and milestone tracking

### Main Functions

- `register-property`: Add new property to the system
- `apply-for-lease`: Tenant application with payment
- `approve-lease`: Landlord approves tenant application
- `create-milestone`: Define verification checkpoints
- `verify-milestone`: Mark milestone as completed
- `release-payment`: Transfer escrowed funds to landlord
- `handle-dispute`: Dispute resolution mechanism

## Getting Started

### Prerequisites
- Clarinet CLI installed
- Stacks wallet configured
- STX tokens for transactions

### Installation

```bash
git clone <repository-url>
cd LeaseX
clarinet check
```

### Testing

```bash
clarinet test
```

### Deployment

```bash
clarinet deploy --testnet
```

## Usage Examples

### Register a Property
```clarity
(contract-call? .lease-escrow register-property
  "123 Main St, City, State"
  u1000000 ;; monthly rent in microSTX
  u12      ;; lease duration in months
  "2BR/1BA apartment with parking")
```

### Apply for Lease
```clarity
(contract-call? .lease-escrow apply-for-lease
  u1 ;; property ID
  u12 ;; desired lease term
)
```

## Security Features

- Multi-signature milestone verification
- Time-locked escrow releases
- Dispute resolution mechanism
- Emergency contract pausing
- Owner-only administrative functions

## Contract Specifications

- **Language**: Clarity
- **Blockchain**: Stacks
- **Token Standard**: STX native tokens
- **Testing Framework**: Clarinet + Vitest

## Development Roadmap

- [x] Core escrow functionality
- [x] Milestone-based payments
- [x] Property registration system
- [ ] Mobile application interface
- [ ] Integration with property management APIs
- [ ] Advanced dispute resolution
- [ ] Multi-token support

## Contributing

1. Fork the repository
2. Create a feature branch
3. Implement changes with tests
4. Submit pull request

## License

MIT License - see LICENSE file for details

## Support

For questions and support, please open an issue on GitHub or contact the development team.

---

**Built with ❤️ for the Stacks ecosystem**