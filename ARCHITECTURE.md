# TimeLockVault Architecture

## Security Architecture

### State Changes Order (Reentrancy Protection)

```solidity
function withdraw() {
    // 1. Checks
    require(!withdrawn);
    require(unlocked);

    // 2. Effects (state changes FIRST)
    deposit.withdrawn = true;

    // 3. Interactions (external calls LAST)
    _transferOut(token, user, amount);
}
```

### Multi-Layer Validation

```
Input → Validation → Authorization → State Update → Transfer → Event
  │         │             │              │             │         │
  └─────────┴─────────────┴──────────────┴─────────────┴─────────┘
          All must pass before state changes
```

## NFT Receipt System

### Purpose
- Proof of deposit ownership
- Potential future transferability
- On-chain verification

### Lifecycle
```
Deposit → Mint NFT → User holds receipt → Withdraw → Burn NFT
```

### Simplified ERC-721
- Basic ownership tracking
- No transfers (in this version)
- Automatic burn on redemption

## Token Support

### Native Currency (ETH/MATIC/BNB)
```solidity
lock(address(0), 0, duration, grace) { value: amount }
→ Contract holds in balance
→ Withdraw via .call{value: amount}
```

### ERC-20 Tokens
```solidity
approve(vault, amount)
→ lock(tokenAddress, amount, duration, grace)
→ Contract calls transferFrom()
→ Withdraw via token.transfer()
```

## Beneficiary System

### Three-Tier Access
1. **Depositor** - Full control until unlock
2. **Grace Period** - Depositor can withdraw, beneficiary cannot
3. **Post-Grace** - Beneficiary can claim if depositor hasn't

```
Timeline:
├─────────── Locked ──────────┤─ Grace ─┤──── Beneficiary Access ────►
│                              │         │
Depositor: ❌ Cannot withdraw  │ ✅ Can  │ ✅ Can (if hasn't already)
Beneficiary: ❌ Cannot         │ ❌ Cannot│ ✅ Can withdraw
```

## Storage Layout

### Main Mappings
```solidity
mapping(address => Deposit[]) deposits
mapping(address => address) beneficiaries
mapping(uint256 => NFTReceipt) nftReceipts
mapping(uint256 => address) nftOwners
```

### Gas Considerations
- Arrays grow with each deposit
- `getAllDeposits()` iterates array (O(n))
- Consider off-chain indexing for large datasets

## Event Architecture

### Indexed Parameters
```solidity
event Locked(
    address indexed user,      // Filterable by user
    uint256 amount,
    ...
    address indexed token,     // Filterable by token
    uint256 nftTokenId
);
```

### Purpose
- Frontend state updates
- Off-chain indexing (The Graph, etc.)
- Audit trail
- Analytics

## Error Handling

### Validation Layer
```
Input → Format check → Range check → Business logic → State validation
         ├─ require()   ├─ require()   ├─ require()    ├─ require()
         └─ "Invalid"   └─ "Out of"    └─ "Not auth"   └─ "Already"
```

### Graceful Degradation
- Token symbol/decimals fallback to defaults
- Non-standard tokens get generic "TOKEN" label
- Continues execution even if metadata fetch fails

## Upgrade Path

### Current: Non-Upgradable
✅ **Advantages:**
- Immutable trust
- No admin keys
- Users know contract won't change

❌ **Limitations:**
- Can't fix bugs
- Can't add features
- Must redeploy for changes

### Future: Proxy Pattern (Optional)
If implementing upgradability:
```
User → Proxy → Implementation (upgradable)
        │
        └─► Storage (preserved across upgrades)
```

## Testing Strategy

### Unit Tests
- Individual function testing
- Edge cases (0 amounts, expired times)
- Access control
- Revert conditions

### Integration Tests
- Full deposit → withdraw flow
- Multi-user scenarios
- Token interactions
- Beneficiary system

### Fuzz Testing
- Random input generation
- Property-based testing
- Invariant checking

## Deployment Checklist

- [ ] Compile with optimizer
- [ ] Run full test suite
- [ ] Deploy to testnet
- [ ] Verify source code
- [ ] Test all functions on testnet
- [ ] Security audit (if production)
- [ ] Deploy to mainnet
- [ ] Verify mainnet contract

## Monitoring & Maintenance

### Key Metrics
- Total Value Locked (TVL)
- Number of active deposits
- Average lock duration
- Beneficiary claim rate

### Event Monitoring
- Watch for unusual patterns
- Track failed transactions
- Monitor gas costs

## Best Practices Demonstrated

1. **Checks-Effects-Interactions** pattern
2. **Reentrancy protection**
3. **Input validation**
4. **Event emission**
5. **Gas optimization** (storage packing)
6. **Graceful error handling**
7. **Clear documentation**
8. **Multi-token support**
9. **Access control**
10. **Immutable security model**

---

This architecture prioritizes **security**, **transparency**, and **user control** above all else.
