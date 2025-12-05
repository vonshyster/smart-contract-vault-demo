# Smart Contract Time-Lock Vault

A production-grade Solidity smart contract for time-locked asset storage with NFT receipts, beneficiary system, and multi-token support.

## 🔐 Features

### Core Functionality
- **Universal Asset Support**: Lock any ERC-20 token or native currency (ETH/MATIC/BNB/etc.)
- **NFT Receipts**: Each deposit receives a unique NFT as proof of ownership
- **Beneficiary System**: Set inheritance beneficiary with customizable grace period
- **Flexible Lock Periods**: From 1 hour to years
- **Extend Locks**: Increase lock duration without withdrawing
- **Reentrancy Protection**: State updates before external calls

### Security Features
- ✅ No owner privileges (can't access user funds)
- ✅ Reentrancy-safe withdrawal pattern
- ✅ State changes before external calls
- ✅ Input validation on all public functions
- ✅ Graceful handling of non-standard tokens
- ✅ Emergency beneficiary access system

## 🎯 Use Cases

### 1. Savings Vaults
Lock assets for forced savings periods:
```solidity
// Lock 1 ETH for 1 year
lock(address(0), 0, 365 days, 30); // 30-day grace period
```

### 2. Vesting Schedules
Create token vesting with cliff periods:
```solidity
// Lock 10,000 tokens for 6 months
lock(tokenAddress, 10000 * 1e18, 180 days, 7);
```

### 3. Inheritance Planning
Protect assets with beneficiary access:
```solidity
// Set beneficiary first
setBeneficiary(inheritanceRecipient);

// Lock assets - beneficiary can access after grace period
lock(tokenAddress, amount, 1 years, 90); // 90-day grace
```

### 4. Time-Locked Escrow
Create trustless escrow with time delays:
```solidity
// Lock funds with specific unlock time
lock(usdcAddress, 1000 * 1e6, 30 days, 7);
```

### 5. Asset Protection
Protect assets from impulsive decisions:
```solidity
// Lock with long duration as commitment device
lock(address(0), 10 ether, 365 days, 30);
```

## 📦 Installation & Deployment

### Prerequisites
```bash
npm install --save-dev hardhat @nomicfoundation/hardhat-toolbox
```

### Compile
```bash
npx hardhat compile
```

### Deploy
```javascript
// deploy.js
const TimeLockVault = await ethers.getContractFactory("TimeLockVault");
const vault = await TimeLockVault.deploy(defaultBeneficiaryAddress);
await vault.deployed();
console.log("Vault deployed to:", vault.address);
```

### Deploy to testnet
```bash
npx hardhat run scripts/deploy.js --network goerli
```

## 🔧 Usage Examples

### Locking Native Currency (ETH)

```javascript
// Lock 1 ETH for 30 days with 7-day grace period
await vault.lock(
  ethers.constants.AddressZero,  // address(0) = native currency
  0,                              // amount ignored for native
  30 * 24 * 60 * 60,             // 30 days in seconds
  7,                              // 7-day grace period
  { value: ethers.utils.parseEther("1.0") }
);
```

### Locking ERC-20 Tokens

```javascript
// 1. Approve vault to spend tokens
const tokenContract = new ethers.Contract(tokenAddress, erc20ABI, signer);
await tokenContract.approve(vaultAddress, amount);

// 2. Lock tokens
await vault.lock(
  tokenAddress,
  amount,
  90 * 24 * 60 * 60,  // 90 days
  14                   // 14-day grace period
);
```

### Setting Beneficiary

```javascript
// Set trusted beneficiary (inheritance recipient)
await vault.setBeneficiary(beneficiaryAddress);
```

### Withdrawing

```javascript
// Withdraw after unlock time
await vault.withdraw(depositId);

// Or beneficiary withdraws after grace period
await vault.withdrawAsBeneficiary(depositorAddress, depositId);
```

### Extending Lock Period

```javascript
// Add 30 more days to existing lock
await vault.extendLock(
  depositId,
  30 * 24 * 60 * 60,  // Additional time
  7                    // New grace period
);
```

### Viewing Deposits

```javascript
// Get all deposits for a user
const deposits = await vault.getAllDeposits(userAddress);

// Get only active (not withdrawn) deposits
const active = await vault.getActiveDeposits(userAddress);

// Get specific deposit
const deposit = await vault.getDeposit(userAddress, depositId);
```

## 📊 Contract Architecture

### Data Structures

**Deposit Struct:**
```solidity
struct Deposit {
    uint256 amount;                 // Amount locked
    uint256 unlockTime;             // When depositor can withdraw
    uint256 beneficiaryUnlockTime;  // When beneficiary can claim
    bool withdrawn;                 // Withdrawal status
    address token;                  // Token address (0 = native)
    uint256 nftTokenId;             // Associated NFT receipt
    string tokenSymbol;             // Token symbol
    uint8 tokenDecimals;            // Token decimals
}
```

**NFT Receipt:**
```solidity
struct NFTReceipt {
    address depositor;    // Original depositor
    uint256 depositId;    // Associated deposit ID
    uint256 mintTime;     // When receipt was minted
    bool redeemed;        // Whether deposit was withdrawn
}
```

### State Variables

- `deposits` - Mapping of user addresses to their deposits
- `beneficiaries` - Mapping of depositors to beneficiary addresses
- `nftReceipts` - NFT receipt data
- `nftOwners` - NFT ownership tracking (simplified ERC-721)

## 🔒 Security Considerations

### Auditing Checklist
- [ ] Reentrancy protection verified
- [ ] Integer overflow/underflow (Solidity 0.8+ protects by default)
- [ ] Access control on privileged functions
- [ ] External call ordering (state changes first)
- [ ] Gas limits on loops
- [ ] Token transfer return value checking
- [ ] Beneficiary system logic
- [ ] Grace period calculations

### Known Limitations

1. **Gas Costs**: `getAllDeposits()` can be expensive for users with many deposits
2. **Token Compatibility**: Non-standard ERC-20 tokens may not work (e.g., rebasing tokens)
3. **No Upgradability**: Contract is immutable once deployed
4. **NFT Transfers**: NFT receipts are non-transferable in this implementation

### Recommended Testing

```javascript
// Test scenarios
1. Lock and withdraw native currency
2. Lock and withdraw ERC-20 tokens
3. Beneficiary withdrawal after grace period
4. Attempted withdrawal before unlock time (should fail)
5. Extend lock period
6. Multiple deposits by same user
7. Setting and changing beneficiary
8. NFT receipt minting and burning
```

## 🧪 Testing

```bash
npx hardhat test
```

Example test structure:
```javascript
describe("TimeLockVault", function () {
  it("Should lock and unlock ETH", async function () {
    // Test implementation
  });

  it("Should allow beneficiary withdrawal after grace", async function () {
    // Test implementation
  });

  // ... more tests
});
```

## 📈 Gas Optimization Tips

1. **Batch Operations**: Lock multiple amounts in fewer transactions
2. **Struct Packing**: Order struct fields by size for storage efficiency
3. **View Functions**: Use `getActiveDeposits()` off-chain to save gas
4. **Events**: Use indexed parameters for efficient filtering

## 🌐 Multi-Chain Support

This contract works on any EVM-compatible chain:
- ✅ Ethereum (mainnet, Sepolia, Goerli)
- ✅ Polygon (MATIC, Mumbai)
- ✅ Binance Smart Chain
- ✅ Avalanche C-Chain
- ✅ Arbitrum
- ✅ Optimism

**Note**: Update the native currency symbol in constructor based on your chain.

## 📚 Technical Documentation

### Constructor Parameters
- `_defaultBeneficiary`: Fallback beneficiary address for users who don't set one

### Public Functions

| Function | Description | Gas Cost |
|----------|-------------|----------|
| `lock()` | Lock assets with time-lock | ~150k gas |
| `withdraw()` | Withdraw unlocked funds | ~80k gas |
| `withdrawAsBeneficiary()` | Beneficiary claim | ~90k gas |
| `extendLock()` | Extend lock duration | ~50k gas |
| `setBeneficiary()` | Set beneficiary | ~45k gas |
| `getDeposit()` | View deposit details | Free (view) |
| `getAllDeposits()` | View all deposits | Free (view) |

### Events

All state changes emit events for frontend/indexer integration:
- `Locked` - New deposit created
- `Withdrawn` - Depositor withdrew
- `BeneficiaryWithdrawn` - Beneficiary claimed
- `LockExtended` - Lock period extended
- `BeneficiarySet` - Beneficiary updated
- `Transfer` - NFT minted/burned (ERC-721)

## 🎓 Learning Resources

This contract demonstrates:
- **Multi-token handling** (native + ERC-20)
- **State machine patterns** (locked → unlocked → withdrawn)
- **Reentrancy protection**
- **NFT integration** (simplified ERC-721)
- **Beneficiary/inheritance system**
- **Time-based access control**
- **Graceful error handling**

## 🚀 Future Enhancements

Potential additions:
- Partial withdrawals
- Transferable NFT receipts (full ERC-721)
- Multi-signature beneficiaries
- Emergency unlock with penalty
- Yield farming integration
- Governance token rewards
- Batch operations

## 📄 License

MIT License - Free to use, modify, and distribute.

## ⚠️ Disclaimer

This code is provided as-is for educational and demonstration purposes. Always conduct thorough security audits before deploying to mainnet with real funds. The author assumes no liability for any losses.

## 🤝 Contributing

Contributions welcome! Areas for improvement:
- Gas optimizations
- Additional test coverage
- Support for more token standards
- Documentation improvements

---

**Built with ❤️ for the Ethereum/Solidity developer community**
