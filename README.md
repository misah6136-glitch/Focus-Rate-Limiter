# Focus-Rate-Limiter

A decentralized focus management system built on the Stacks blockchain using Clarity smart contracts. This project implements adaptive rate limiting and behavioral controls to help users maintain focus and reduce digital distractions.

## Overview

Focus-Rate-Limiter is designed to cap distractions per hour with adaptive cooldowns, helping users build better digital habits through blockchain-enforced accountability. The system uses three interconnected smart contracts to manage focus states, penalize context switching, and smooth out dopamine-triggering events.

## Features

### 🎯 Adaptive Rate Limiting
- Caps the number of distracting interactions per hour
- Dynamic cooldown periods that adjust based on user behavior
- Focus streak tracking and rewards

### 💰 Context Switch Penalty
- Adds cost to app switching based on recent focus streaks
- Tracks switching frequency and patterns
- Implements penalty mechanisms for excessive context switching

### 🎪 Dopamine Smoothing
- Spaces rewarding events to avoid habit spikes
- Prevents dopamine-driven usage patterns
- Implements event queuing and delayed gratification

### 🚨 Emergency Override
- One-tap bypass for critical situations
- Comprehensive audit logging of all override events
- Usage limits to prevent abuse

## Smart Contracts

### context-switch-penalty
Monitors and penalizes frequent context switching between applications. The contract tracks focus streaks and applies increasing penalties for users who break their focus frequently.

**Key Functions:**
- Track focus sessions
- Calculate switch penalties
- Maintain focus streak history
- Reset and pause mechanisms

### dopamine-smoothing
Manages the timing and distribution of rewarding events to prevent addictive behavior patterns. This contract ensures that notifications and rewards are spaced appropriately.

**Key Functions:**
- Queue reward events
- Calculate optimal spacing intervals
- Track dopamine metrics
- Distribute rewards smoothly

### emergency-override
Provides a controlled bypass mechanism for urgent situations while maintaining complete audit trails.

**Key Functions:**
- Emergency access control
- Audit log management
- Override cooldown enforcement
- Usage analytics

## Technical Stack

- **Blockchain:** Stacks
- **Smart Contract Language:** Clarity
- **Development Tool:** Clarinet
- **Testing Framework:** Vitest

## Getting Started

### Prerequisites

- [Clarinet](https://github.com/hirosystems/clarinet) installed
- Node.js (v14 or higher)
- Git

### Installation

```bash
# Clone the repository
git clone https://github.com/misah6136-glitch/Focus-Rate-Limiter.git

# Navigate to the project directory
cd Focus-Rate-Limiter

# Install dependencies
npm install
```

### Development

```bash
# Check contract syntax
clarinet check

# Run tests
npm test

# Start local development environment
clarinet console
```

## Project Structure

```
Focus-Rate-Limiter/
├── contracts/
│   ├── context-switch-penalty.clar
│   ├── dopamine-smoothing.clar
│   └── emergency-override.clar
├── tests/
│   └── (test files)
├── settings/
│   ├── Devnet.toml
│   ├── Testnet.toml
│   └── Mainnet.toml
├── Clarinet.toml
├── package.json
└── README.md
```

## Usage

### Initialize Focus Session

Start tracking your focus session by interacting with the `context-switch-penalty` contract. The system will begin monitoring your activity and calculating penalties for context switches.

### Queue Rewards

Use the `dopamine-smoothing` contract to queue rewarding events. The contract will automatically space them out to prevent habit spikes.

### Emergency Access

In critical situations, activate the `emergency-override` contract. Note that all override usage is logged and subject to cooldown periods.

## Configuration

Edit the `Clarinet.toml` file to configure contract deployment parameters and network settings.

## Testing

All contracts include comprehensive test coverage:

```bash
npm test
```

## Contributing

1. Fork the repository
2. Create a feature branch (`git checkout -b feature/amazing-feature`)
3. Commit your changes (`git commit -m 'Add amazing feature'`)
4. Push to the branch (`git push origin feature/amazing-feature`)
5. Open a Pull Request

## Security

This project implements several security features:
- Audit logging for all critical operations
- Rate limiting on override mechanisms
- Immutable focus streak records
- Access control for administrative functions

## License

This project is open source and available under the MIT License.

## Contact

Project Link: [https://github.com/misah6136-glitch/Focus-Rate-Limiter](https://github.com/misah6136-glitch/Focus-Rate-Limiter)

## Acknowledgments

- Built with [Clarinet](https://github.com/hirosystems/clarinet)
- Powered by [Stacks Blockchain](https://www.stacks.co/)
- Inspired by digital wellbeing research and behavioral economics
