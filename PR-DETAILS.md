# Parking Space Finder Smart Contracts

## Description

This PR introduces two core smart contracts for the Parking-Space-Finder system, enabling real-time parking availability tracking and navigation with reservation capabilities in congested urban areas.

## Changes Made

### New Contracts

#### 1. availability-tracker.clar (296 lines)
A comprehensive contract for managing parking location data through crowdsourcing and sensor integration.

**Key Features:**
- **Location Registration**: Register new parking locations with capacity, coordinates, and pricing
- **Space Tracking**: Real-time monitoring of individual parking space occupancy
- **Operator Authorization**: Multi-operator support for parking lot management
- **Crowdsourced Reports**: Community-driven availability updates with confidence scoring
- **Statistics**: Track occupancy rates, peak hours, and usage patterns
- **Global Metrics**: System-wide availability and occupancy analytics

**Public Functions:**
- `register-location`: Create new parking locations
- `authorize-operator`: Grant management permissions
- `update-space-status`: Update individual space availability
- `submit-availability-report`: Submit crowdsourced data
- `toggle-location-status`: Enable/disable locations

**Read-Only Functions:**
- `get-location`: Retrieve location details
- `get-space-status`: Check individual space status
- `get-location-stats`: Access location-specific statistics
- `get-global-stats`: View system-wide metrics
- `is-authorized-operator`: Verify operator permissions

#### 2. navigation-guide.clar (391 lines)
A navigation and reservation system that helps drivers find and secure parking spots.

**Key Features:**
- **Space Reservations**: Reserve parking spots with time-based expiration
- **Check-in System**: Confirm arrival at reserved locations
- **Navigation Routes**: Create and track routes to parking locations
- **Distance Calculation**: Estimate distances between coordinates
- **User Statistics**: Track reservation history and spending
- **Automated Expiration**: Handle expired reservations automatically
- **Nearest Spot Caching**: Optimize location searches

**Public Functions:**
- `create-reservation`: Reserve parking spaces with payment
- `cancel-reservation`: Cancel active reservations
- `checkin-reservation`: Check in to reserved spots
- `complete-reservation`: Mark reservations as completed
- `create-route`: Generate navigation routes
- `find-nearest-spots`: Discover nearby available parking
- `release-expired-reservation`: Clean up expired bookings

**Read-Only Functions:**
- `get-reservation`: Retrieve reservation details
- `get-user-reservation`: Check user's active reservations
- `is-space-reserved`: Verify space reservation status
- `get-route`: Access route information
- `get-user-stats`: View user statistics
- `get-global-reservation-stats`: System-wide reservation metrics
- `check-reservation-validity`: Validate active reservations

## Technical Details

### Contract Architecture
- **No Cross-Contract Calls**: Contracts are independent and self-contained
- **Data Validation**: Comprehensive input validation and error handling
- **Access Control**: Owner and operator-based permissions
- **State Management**: Efficient use of maps and data variables
- **Statistics Tracking**: Real-time analytics and reporting

### Data Structures
- **Maps**: Used for locations, spaces, reservations, routes, and statistics
- **Data Variables**: Global counters and configuration values
- **Error Handling**: Custom error codes for precise failure reporting

### Security Considerations
- Authorization checks on sensitive operations
- Owner-only functions for critical management tasks
- Validation of payment amounts and durations
- Prevention of double-booking through reservation checks

## Testing

Contracts have been validated using:
```bash
clarinet check
```
**Result**: ✔ 2 contracts checked successfully

Test files generated:
- `tests/availability-tracker.test.ts`
- `tests/navigation-guide.test.ts`

## Usage Example

### Registering a Parking Location
```clarity
(contract-call? .availability-tracker register-location
  "Downtown Plaza"
  "parking-lot"
  u50
  40750000
  -73970000
  u5
)
```

### Creating a Reservation
```clarity
(contract-call? .navigation-guide create-reservation
  u1
  u10
  u144
  u500
)
```

### Updating Space Status
```clarity
(contract-call? .availability-tracker update-space-status
  u1
  u10
  true
  (some tx-sender)
  (some "SENSOR-001")
)
```

## Future Enhancements

- Integration between contracts for automated availability updates
- Price calculation based on demand and time of day
- Reputation system for crowdsourced reporters
- Advanced route optimization algorithms
- Payment token integration
- Mobile app integration hooks

## Dependencies

- **Clarinet**: v2.x
- **Clarity**: v2
- **Node.js**: v18+

## Files Modified/Added

- ✅ `contracts/availability-tracker.clar` (new)
- ✅ `contracts/navigation-guide.clar` (new)
- ✅ `tests/availability-tracker.test.ts` (new)
- ✅ `tests/navigation-guide.test.ts` (new)
- ✅ `Clarinet.toml` (updated)

## Checklist

- [x] Contracts implement all required features
- [x] No cross-contract calls or trait usage
- [x] Code is clean and well-commented
- [x] Contracts pass `clarinet check`
- [x] Each contract is 150+ lines
- [x] Error handling implemented
- [x] Read-only functions provided
- [x] Test files generated

## Additional Notes

The contracts are designed to be modular and extensible. They provide a solid foundation for a blockchain-based parking management system that can scale to serve multiple cities and parking operators.
