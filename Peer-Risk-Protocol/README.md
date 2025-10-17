# Decentralized Mutual Insurance Protocol

A community-governed insurance platform built on Stacks blockchain enabling peer-to-peer risk pooling with democratic claims processing, multi-policy support, and transparent treasury management.

## Overview

This smart contract implements a decentralized mutual insurance system where community members can:
- Purchase insurance policies across multiple categories
- File and vote on insurance claims
- Participate in governance through token staking
- Manage a shared treasury democratically

## Features

### Multi-Category Insurance
- Auto insurance
- Health insurance
- Home insurance
- Life insurance
- Customizable risk parameters per category

### Democratic Claims Processing
- Community-based voting on claims
- Weighted voting based on governance stake
- Configurable voting periods
- Transparent claim resolution

### Governance System
- Stake-based voting power
- Proposal submission and voting
- Fee adjustment mechanisms
- Treasury disbursement controls
- Parameter updates

### Risk Management
- Category-specific risk pools
- Dynamic premium calculation
- Risk-adjusted pricing
- Coverage limits per category

## Contract Constants

### Error Codes
- `ERR-UNAUTHORIZED-ACCESS (401)`: Unauthorized operation
- `ERR-INVALID-POLICY-STATE (402)`: Invalid policy state
- `ERR-INSUFFICIENT-BALANCE (403)`: Insufficient balance
- `ERR-POLICY-NOT-FOUND (404)`: Policy not found
- `ERR-CLAIM-NOT-FOUND (405)`: Claim not found
- `ERR-RESOURCE-ALREADY-EXISTS (406)`: Resource already exists
- `ERR-INVALID-AMOUNT-PROVIDED (407)`: Invalid amount
- `ERR-POLICY-COVERAGE-EXPIRED (408)`: Policy expired
- `ERR-CLAIM-ALREADY-FINALIZED (409)`: Claim already finalized
- `ERR-VOTING-WINDOW-CLOSED (410)`: Voting period ended
- `ERR-DUPLICATE-VOTE-DETECTED (411)`: Duplicate vote
- `ERR-INSUFFICIENT-GOVERNANCE-STAKE (412)`: Insufficient stake
- `ERR-INVALID-INPUT-PARAMETERS (413)`: Invalid parameters

### Protocol Parameters
- Minimum premium: 100,000 micro-STX
- Minimum coverage: 1,000,000 micro-STX
- Voting stake threshold: 1,000,000 micro-STX
- Governance voting duration: 1,440 blocks
- Claim evaluation duration: 144 blocks
- Platform fee: 2.5% (250 basis points)

## Getting Started

### Prerequisites
- Stacks blockchain node or access to testnet/mainnet
- Clarity CLI for deployment
- STX tokens for transactions

### Deployment

1. Initialize risk parameters:
```clarity
(contract-call? .insurance-protocol configure-initial-risk-parameters)
```

2. The contract is now ready to accept policy purchases and governance participation.

## Usage

### For Policyholders

#### Purchase Insurance Policy
```clarity
(contract-call? .insurance-protocol initiate-insurance-policy
  u10000000    ;; coverage amount
  u4320        ;; duration in blocks (approximately 30 days)
  "auto"       ;; category
  (some u"Vehicle: 2020 Tesla Model 3"))  ;; metadata
```

#### File a Claim
```clarity
(contract-call? .insurance-protocol file-insurance-claim
  u1           ;; policy ID
  u5000000     ;; compensation requested
  u"Accident on highway, vehicle totaled"  ;; description
  (some 0x1234...))  ;; evidence hash (optional)
```

### For Governance Participants

#### Stake Tokens
```clarity
(contract-call? .insurance-protocol deposit-governance-stake
  u2000000)  ;; stake amount
```

#### Vote on Claims
```clarity
(contract-call? .insurance-protocol cast-claim-verdict
  u1     ;; claim ID
  true)  ;; approve (true) or reject (false)
```

#### Finalize Claim
After voting period ends:
```clarity
(contract-call? .insurance-protocol finalize-claim-outcome
  u1)  ;; claim ID
```

#### Submit Governance Proposal
```clarity
(contract-call? .insurance-protocol submit-governance-proposal
  u1      ;; action type (1=fee adjustment, 2=parameter update, 3=treasury)
  u"Reduce platform fees"  ;; title
  u"Proposal to reduce platform fees from 2.5% to 2%"  ;; description
  u200)   ;; numerical parameter (200 basis points = 2%)
```

#### Vote on Proposals
```clarity
(contract-call? .insurance-protocol cast-proposal-vote
  u1     ;; proposal ID
  true)  ;; support (true) or oppose (false)
```

#### Execute Approved Proposal
After voting period:
```clarity
(contract-call? .insurance-protocol execute-approved-proposal
  u1)  ;; proposal ID
```

### Administrative Functions

#### Terminate Expired Policy
```clarity
(contract-call? .insurance-protocol terminate-expired-coverage
  u1)  ;; policy ID
```

#### Withdraw Stake
After cooldown period (1,440 blocks):
```clarity
(contract-call? .insurance-protocol withdraw-governance-stake
  u1000000)  ;; withdrawal amount
```

## Read-Only Functions

### Query Policy Details
```clarity
(contract-call? .insurance-protocol retrieve-policy-details u1)
```

### Query Claim Details
```clarity
(contract-call? .insurance-protocol retrieve-claim-details u1)
```

### Check Participant Stake
```clarity
(contract-call? .insurance-protocol retrieve-participant-stake 'ST1PQHQKV0RJXZFY1DGX8MNSNYVE3VGZJSRTPGZGM)
```

### Get Proposal Information
```clarity
(contract-call? .insurance-protocol retrieve-proposal-details u1)
```

### View Risk Pool Status
```clarity
(contract-call? .insurance-protocol retrieve-risk-pool-status "auto")
```

### Protocol Statistics
```clarity
(contract-call? .insurance-protocol retrieve-protocol-statistics)
```

### Estimate Premium
```clarity
(contract-call? .insurance-protocol calculate-premium-estimate
  u10000000  ;; coverage
  "auto"     ;; category
  u4320)     ;; duration
```

## Risk Categories

### Auto Insurance
- Baseline rate: 3% (300 basis points)
- Risk multiplier: 120%
- Max coverage: 50,000,000 micro-STX

### Health Insurance
- Baseline rate: 4% (400 basis points)
- Risk multiplier: 150%
- Max coverage: 100,000,000 micro-STX

### Home Insurance
- Baseline rate: 2.5% (250 basis points)
- Risk multiplier: 110%
- Max coverage: 200,000,000 micro-STX

### Life Insurance
- Baseline rate: 2% (200 basis points)
- Risk multiplier: 100%
- Max coverage: 500,000,000 micro-STX

## Architecture

### Data Structures

**Insurance Policies**
- Policy holder address
- Coverage value and premium
- Coverage period (start/end blocks)
- Policy status (active, expired, claimed, cancelled)
- Insurance category
- Optional metadata

**Insurance Claims**
- Associated policy ID
- Claim submitter
- Compensation amount
- Detailed description
- Submission timestamp
- Claim status
- Vote tallies
- Optional evidence hash

**Governance Stakes**
- Staked token amount
- Stake initialization block
- Accumulated voting power

**Governance Proposals**
- Proposal creator
- Action type
- Title and description
- Numerical parameter
- Vote tallies
- Voting period
- Execution status

### Premium Calculation

Premiums are calculated using a risk-adjusted formula:

```
base_premium = (coverage_value × baseline_rate) / 10000
risk_adjusted = (base_premium × risk_multiplier) / 100
duration_adjusted = risk_adjusted + (risk_adjusted × duration_factor) / 10
total_cost = duration_adjusted + platform_fee
```

## Governance Mechanisms

### Proposal Types

1. **Fee Adjustment**: Modify platform fee percentage
2. **Parameter Update**: Update protocol parameters
3. **Treasury Disbursement**: Authorize treasury withdrawals

### Voting Requirements

- Minimum stake: 1,000,000 micro-STX
- Voting power: Proportional to staked amount
- One vote per address per proposal/claim
- Simple majority for passage

### Voting Periods

- Governance proposals: 1,440 blocks (approximately 10 days)
- Claims evaluation: 144 blocks (approximately 1 day)