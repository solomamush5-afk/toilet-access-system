
## Overview

This smart contract manages a decentralized system where users can purchase access tokens to unlock public toilet facilities. Facility operators can register their locations, set pricing, maintain hygiene standards, and receive payments directly through the blockchain.

## Core Features

### Facility Management
- Register new toilet facilities with location and amenities
- Update facility status and pricing dynamically
- Track usage statistics and revenue per location
- Deactivate or remove facilities when needed

### Access Control
- Purchase access tokens for specific facilities
- Single-use token verification system
- Time-limited access windows
- Automatic token expiration after use

### Payment System
- Micropayment infrastructure for per-use charges
- Direct payment to facility operators
- Transaction history tracking
- Revenue distribution management

### Quality Assurance
- Rating system for facilities (1-5 scale)
- User feedback collection
- Operator reputation tracking
- Facility verification status

## How It Works

1. **Facility Registration**: Operators register their toilet facilities with location details, pricing, and amenities
2. **Token Purchase**: Users buy access tokens by paying the facility fee
3. **Access Verification**: Users present their token to unlock the facility
4. **Usage Tracking**: System records the visit and marks token as used
5. **Rating & Feedback**: Users can rate facilities after use

## Contract Functions

### Operator Functions
- `register-facility`: Add a new toilet facility to the network
- `update-facility-price`: Adjust access pricing
- `deactivate-facility`: Temporarily disable a facility
- `withdraw-earnings`: Collect revenue from facility usage

### User Functions
- `purchase-access`: Buy a single-use access token
- `verify-access`: Validate token and unlock facility
- `rate-facility`: Submit rating after usage
- `check-access-status`: View token validity

### Query Functions
- `get-facility-info`: Retrieve facility details
- `get-user-balance`: Check available tokens
- `get-facility-stats`: View usage statistics
- `get-operator-earnings`: Check revenue totals

## Configuration Files

- `Clarinet.toml`: Project configuration
- `package.json`: Node.js dependencies
- `settings/`: Network-specific deployment settings

## Development

```bash
# Check contract syntax
clarinet check

# Run test suite
clarinet test

# Open console for testing
clarinet console
```

## Project Structure

```
toilet-access-system/
├── contracts/
│   └── toilet-access.clar
├── tests/
├── settings/
├── docs/
├── Clarinet.toml
├── package.json
└── README.md
```

## Security Considerations

- Single-use tokens prevent double-spending
- Time-based expiration limits token validity
- Operator-only functions protected by principal checks
- Payment atomicity ensures reliable transactions

## Use Cases

- Shopping malls and retail centers
- Transportation hubs (airports, train stations)
- Parks and recreational areas
- Highway rest stops
- Event venues and stadiums

## Future Enhancements

- Multi-token packages at discounted rates
- Subscription models for frequent users
- Integration with mobile apps for QR code scanning
- Emergency access protocols
- Maintenance scheduling system
