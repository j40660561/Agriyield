# 🌾 Agriyield - Farm Yield Tokenization Platform

> Revolutionizing agriculture by tokenizing future crop yields as tradeable assets on the Stacks blockchain

## 🚀 Overview

Agriyield enables farmers to tokenize and sell their future crop yields before harvest, providing immediate liquidity while allowing investors to participate in agricultural markets. Each yield is represented as a unique token with detailed metadata about the farm, crop, and expected harvest.

## ✨ Key Features

- 🌱 **Yield Tokenization**: Convert future crop yields into tradeable tokens
- 💰 **Marketplace Trading**: Buy and sell yield tokens with automatic escrow
- 📊 **Farmer Reputation System**: Track success rates and accuracy metrics
- 🔒 **Harvest Verification**: Secure recording of actual vs expected yields
- 📍 **Detailed Metadata**: Farm location, soil type, irrigation, and organic certification
- ⏰ **Time-locked Harvests**: Prevents premature harvest claims
- 💎 **ROI Tracking**: Calculate return on investment for completed harvests

## 🛠️ Smart Contract Functions

### Core Yield Management

#### `create-yield`
Creates a new tokenized yield with farm and crop details.

**Parameters:**
- `crop-type`: Type of crop (e.g., "Corn", "Wheat")
- `expected-quantity`: Expected harvest amount
- `harvest-block`: Block height when harvest is expected
- `price-per-unit`: Price per unit of crop
- `location`: Farm location
- `farm-size`: Size of farm in acres
- `soil-type`: Type of soil
- `irrigation-method`: Irrigation system used
- `organic-certified`: Boolean for organic certification

**Returns:** `(ok yield-id)` or error

#### `record-harvest`
Records actual harvest results (farmer only).

**Parameters:**
- `yield-id`: ID of the yield token
- `actual-quantity`: Actual amount harvested

### Marketplace Functions

#### `list-yield-for-sale`
Lists a yield token for sale in the marketplace.

**Parameters:**
- `yield-id`: ID of the yield to sell
- `sale-price`: Price in microSTX
- `expires-in-blocks`: How long the listing remains active

#### `buy-yield`
Purchases a listed yield token.

**Parameters:**
- `yield-id`: ID of the yield to purchase

#### `claim-harvest-reward`
Claims the harvest payout after completion (buyer only).

**Parameters:**
- `yield-id`: ID of the harvested yield

### Read-Only Functions

#### `get-yield`
Retrieves yield token information.

#### `get-farmer-yields`
Gets all yield IDs for a specific farmer.

#### `get-farmer-reputation`
Returns reputation metrics for a farmer.

#### `get-yield-roi`
Calculates ROI for completed harvests.

## 📋 Usage Examples

### Creating a Yield Token

```clarity
(contract-call? .agriyield create-yield 
    "Organic Tomatoes"     ;; crop-type
    u1000                  ;; expected-quantity (1000 lbs)
    u150000               ;; harvest-block (roughly 6 months)
    u500000               ;; price-per-unit (5 STX per lb)
    "Iowa, USA"           ;; location
    u50                   ;; farm-size (50 acres)
    "Loamy"              ;; soil-type
    "Drip Irrigation"    ;; irrigation-method
    true                 ;; organic-certified
)
```

### Listing for Sale

```clarity
(contract-call? .agriyield list-yield-for-sale
    u1                    ;; yield-id
    u400000000           ;; sale-price (400 STX total)
    u14400               ;; expires-in-blocks (30 days)
)
```

### Buying a Yield

```clarity
(contract-call? .agriyield buy-yield u1)
```

### Recording Harvest

```clarity
(contract-call? .agriyield record-harvest
    u1          ;; yield-id
    u950        ;; actual-quantity (950 lbs harvested)
)
```

## 🎯 Use Cases

### For Farmers 🚜
- **Immediate Liquidity**: Get paid before harvest
- **Risk Transfer**: Share crop risks with investors
- **Reputation Building**: Build credibility through successful harvests
- **Market Access**: Reach global investors

### For Investors 💼
- **Agricultural Exposure**: Invest in farming without owning land
- **Diversification**: Add agricultural assets to portfolio
- **Transparency**: Full visibility into farm operations
- **Potential Returns**: Profit from successful harvests

### For the Ecosystem 🌍
- **Food Security**: Support sustainable farming practices
- **Rural Development**: Inject capital into agricultural communities
- **Innovation**: Encourage modern farming techniques
- **Data Collection**: Build agricultural performance databases

## 🔐 Security Features

- **Access Control**: Only farmers can create and harvest their yields
- **Time Locks**: Prevents premature harvest claims
- **Reputation System**: Tracks farmer reliability over time
- **Escrow Mechanism**: Secure payment handling
- **Expiration Handling**: Automatic cleanup of expired listings

## 🧪 Testing

Deploy to Clarinet testnet and test the following scenarios:

1. **Happy Path**: Create → List → Buy → Harvest → Claim
2. **Edge Cases**: Expired listings, unauthorized access, double spending
3. **Reputation**: Multiple harvests to verify reputation calculations
4. **Market Dynamics**: Multiple buyers, price discovery

## 📊 Data Structures

The contract stores:
- **Yields**: Core yield token data
- **Metadata**: Detailed farm information  
- **Marketplace**: Active listings and pricing
- **Reputation**: Farmer performance metrics
- **Ownership**: Farmer and buyer relationships

## 🚦 Error Codes

- `u1000`: Not authorized
- `u1001`: Yield not found
- `u1002`: Yield already exists
- `u1003`: Insufficient payment
- `u1004`: Yield not for sale
- `u1005`: Yield expired
- `u1006`: Cannot buy own yield
- `u1007`: Yield already harvested
- `u1008`: Harvest too early
- `u1009`: Not yield owner
- `u1010`: Yield not mature

## 📈 Future Enhancements

- Weather integration for risk assessment
- Insurance mechanisms for crop failures
- Fractional ownership of yield tokens  
- Cross-chain compatibility
- Mobile app for farmers
- AI-powered yield predictions

## 🤝 Contributing

This is an open-source project. Feel free to submit issues and pull requests to improve the platform.

---

**🌾 Grow your future with Agriyield! 🌾**