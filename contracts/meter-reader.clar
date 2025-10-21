;; UtilityBillingAutomated - Meter Reader Contract
;; Automated utility billing system with smart meter integration and transparent billing calculations

;; Constants
(define-constant CONTRACT_OWNER tx-sender)
(define-constant ERR_UNAUTHORIZED (err u1000))
(define-constant ERR_INVALID_METER (err u1001))
(define-constant ERR_METER_NOT_FOUND (err u1002))
(define-constant ERR_INVALID_READING (err u1003))
(define-constant ERR_CUSTOMER_NOT_FOUND (err u1004))
(define-constant ERR_INVALID_PAYMENT (err u1005))
(define-constant ERR_BILLING_ERROR (err u1006))
(define-constant ERR_INSUFFICIENT_BALANCE (err u1007))
(define-constant ERR_INVALID_RATE (err u1008))
(define-constant ERR_ALREADY_PAID (err u1009))

;; Utility types
(define-constant UTILITY_ELECTRICITY u1)
(define-constant UTILITY_WATER u2)
(define-constant UTILITY_GAS u3)
(define-constant UTILITY_HEATING u4)

;; Billing periods
(define-constant BILLING_MONTHLY u30)
(define-constant BILLING_QUARTERLY u90)
(define-constant BILLING_ANNUAL u365)

;; Rate periods (time-of-use)
(define-constant RATE_PEAK u1)
(define-constant RATE_OFF_PEAK u2)
(define-constant RATE_SHOULDER u3)
(define-constant RATE_STANDARD u4)

;; Data Maps and Variables

;; Utility companies registry
(define-map utility-companies
  { company-id: uint }
  {
    name: (string-ascii 100),
    utility-type: uint,
    base-rate: uint,
    peak-rate: uint,
    off-peak-rate: uint,
    connection-fee: uint,
    active: bool
  }
)

;; Customer accounts
(define-map customer-accounts
  { customer-id: uint }
  {
    owner: principal,
    name: (string-ascii 100),
    address: (string-ascii 200),
    account-balance: uint,
    auto-pay: bool,
    payment-method: (string-ascii 50),
    active: bool,
    created-at: uint
  }
)

;; Smart meters registry
(define-map smart-meters
  { meter-id: uint }
  {
    customer-id: uint,
    company-id: uint,
    utility-type: uint,
    meter-serial: (string-ascii 50),
    installation-date: uint,
    last-reading: uint,
    last-reading-date: uint,
    status: (string-ascii 20),
    multiplier: uint
  }
)

;; Meter readings history
(define-map meter-readings
  { reading-id: uint }
  {
    meter-id: uint,
    reading-value: uint,
    reading-date: uint,
    reading-type: (string-ascii 20),
    usage-period: uint,
    rate-period: uint,
    validated: bool
  }
)

;; Billing records
(define-map billing-records
  { bill-id: uint }
  {
    customer-id: uint,
    meter-id: uint,
    billing-period-start: uint,
    billing-period-end: uint,
    usage-amount: uint,
    rate-applied: uint,
    base-charge: uint,
    usage-charge: uint,
    taxes: uint,
    total-amount: uint,
    due-date: uint,
    paid: bool,
    payment-date: uint
  }
)

;; Payment records
(define-map payment-records
  { payment-id: uint }
  {
    customer-id: uint,
    bill-id: uint,
    payment-amount: uint,
    payment-method: (string-ascii 50),
    payment-date: uint,
    transaction-id: (string-ascii 100),
    status: (string-ascii 20)
  }
)

;; Rate structures
(define-map rate-structures
  { rate-id: uint }
  {
    company-id: uint,
    utility-type: uint,
    tier-1-limit: uint,
    tier-1-rate: uint,
    tier-2-limit: uint,
    tier-2-rate: uint,
    tier-3-rate: uint,
    seasonal-adjustment: uint,
    effective-date: uint
  }
)

;; Global counters
(define-data-var next-company-id uint u1)
(define-data-var next-customer-id uint u1)
(define-data-var next-meter-id uint u1)
(define-data-var next-reading-id uint u1)
(define-data-var next-bill-id uint u1)
(define-data-var next-payment-id uint u1)
(define-data-var next-rate-id uint u1)
(define-data-var total-revenue uint u0)

;; Private Functions

;; Calculate usage between two readings
(define-private (calculate-usage (current-reading uint) (previous-reading uint) (multiplier uint))
  (if (>= current-reading previous-reading)
      (* (- current-reading previous-reading) multiplier)
      u0  ;; Handle meter rollover or error
  )
)

;; Calculate tiered billing based on usage
(define-private (calculate-tiered-billing (usage uint) (rate-structure-data (tuple (company-id uint) (utility-type uint) (tier-1-limit uint) (tier-1-rate uint) (tier-2-limit uint) (tier-2-rate uint) (tier-3-rate uint) (seasonal-adjustment uint) (effective-date uint))))
  (let ((tier-1-usage (if (<= usage (get tier-1-limit rate-structure-data)) usage (get tier-1-limit rate-structure-data)))
        (tier-2-usage (if (<= usage (get tier-1-limit rate-structure-data))
                         u0
                         (if (<= usage (get tier-2-limit rate-structure-data))
                             (- usage (get tier-1-limit rate-structure-data))
                             (- (get tier-2-limit rate-structure-data) (get tier-1-limit rate-structure-data)))))
        (tier-3-usage (if (<= usage (get tier-2-limit rate-structure-data))
                         u0
                         (- usage (get tier-2-limit rate-structure-data)))))
    (+ (* tier-1-usage (get tier-1-rate rate-structure-data))
       (* tier-2-usage (get tier-2-rate rate-structure-data))
       (* tier-3-usage (get tier-3-rate rate-structure-data)))
  )
)

;; Calculate taxes and fees
(define-private (calculate-taxes (usage-charge uint) (base-charge uint))
  (let ((subtotal (+ usage-charge base-charge)))
    (/ (* subtotal u8) u100)  ;; 8% tax rate
  )
)

;; Validate meter reading
(define-private (validate-reading (meter-id uint) (new-reading uint) (previous-reading uint))
  (and (> new-reading u0)
       (>= new-reading previous-reading)
       (< (- new-reading previous-reading) u1000000))  ;; Reasonable usage limit
)

;; Get rate for time period
(define-private (get-time-based-rate (company-data (tuple (name (string-ascii 100)) (utility-type uint) (base-rate uint) (peak-rate uint) (off-peak-rate uint) (connection-fee uint) (active bool))) (rate-period uint))
  (if (is-eq rate-period RATE_PEAK)
      (get peak-rate company-data)
      (if (is-eq rate-period RATE_OFF_PEAK)
          (get off-peak-rate company-data)
          (get base-rate company-data)
      )
  )
)

;; Public Functions

;; Register utility company
(define-public (register-utility-company (name (string-ascii 100)) (utility-type uint) (base-rate uint) (peak-rate uint) (off-peak-rate uint) (connection-fee uint))
  (let ((company-id (var-get next-company-id)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (and (> base-rate u0) (<= utility-type u4)) ERR_INVALID_METER)
    
    (map-set utility-companies { company-id: company-id }
      {
        name: name,
        utility-type: utility-type,
        base-rate: base-rate,
        peak-rate: peak-rate,
        off-peak-rate: off-peak-rate,
        connection-fee: connection-fee,
        active: true
      }
    )
    
    (var-set next-company-id (+ company-id u1))
    (ok company-id)
  )
)

;; Register customer account
(define-public (register-customer (name (string-ascii 100)) (address (string-ascii 200)))
  (let ((customer-id (var-get next-customer-id)))
    (asserts! (> (len name) u0) ERR_CUSTOMER_NOT_FOUND)
    
    (map-set customer-accounts { customer-id: customer-id }
      {
        owner: tx-sender,
        name: name,
        address: address,
        account-balance: u0,
        auto-pay: false,
        payment-method: "manual",
        active: true,
        created-at: stacks-block-height
      }
    )
    
    (var-set next-customer-id (+ customer-id u1))
    (ok customer-id)
  )
)

;; Install smart meter
(define-public (install-meter (customer-id uint) (company-id uint) (utility-type uint) (meter-serial (string-ascii 50)) (initial-reading uint))
  (let ((meter-id (var-get next-meter-id)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? customer-accounts { customer-id: customer-id })) ERR_CUSTOMER_NOT_FOUND)
    (asserts! (is-some (map-get? utility-companies { company-id: company-id })) ERR_INVALID_METER)
    
    (map-set smart-meters { meter-id: meter-id }
      {
        customer-id: customer-id,
        company-id: company-id,
        utility-type: utility-type,
        meter-serial: meter-serial,
        installation-date: stacks-block-height,
        last-reading: initial-reading,
        last-reading-date: stacks-block-height,
        status: "active",
        multiplier: u1
      }
    )
    
    (var-set next-meter-id (+ meter-id u1))
    (ok meter-id)
  )
)

;; Submit meter reading
(define-public (submit-reading (meter-id uint) (reading-value uint) (rate-period uint))
  (let ((meter-data (unwrap! (map-get? smart-meters { meter-id: meter-id }) ERR_METER_NOT_FOUND))
        (reading-id (var-get next-reading-id))
        (previous-reading (get last-reading meter-data)))
    
    (asserts! (validate-reading meter-id reading-value previous-reading) ERR_INVALID_READING)
    
    ;; Record the reading
    (map-set meter-readings { reading-id: reading-id }
      {
        meter-id: meter-id,
        reading-value: reading-value,
        reading-date: stacks-block-height,
        reading-type: "smart-meter",
        usage-period: (- stacks-block-height (get last-reading-date meter-data)),
        rate-period: rate-period,
        validated: true
      }
    )
    
    ;; Update meter with latest reading
    (map-set smart-meters { meter-id: meter-id }
      {
        customer-id: (get customer-id meter-data),
        company-id: (get company-id meter-data),
        utility-type: (get utility-type meter-data),
        meter-serial: (get meter-serial meter-data),
        installation-date: (get installation-date meter-data),
        last-reading: reading-value,
        last-reading-date: stacks-block-height,
        status: (get status meter-data),
        multiplier: (get multiplier meter-data)
      }
    )
    
    (var-set next-reading-id (+ reading-id u1))
    (ok reading-id)
  )
)

;; Generate bill
(define-public (generate-bill (meter-id uint) (billing-period-start uint) (billing-period-end uint))
  (let ((meter-data (unwrap! (map-get? smart-meters { meter-id: meter-id }) ERR_METER_NOT_FOUND))
        (company-data (unwrap! (map-get? utility-companies { company-id: (get company-id meter-data) }) ERR_INVALID_METER))
        (bill-id (var-get next-bill-id))
        (usage (calculate-usage (get last-reading meter-data) u0 (get multiplier meter-data))))
    
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (< billing-period-start billing-period-end) ERR_BILLING_ERROR)
    
    (let ((base-charge (get connection-fee company-data))
          (usage-charge (* usage (get base-rate company-data)))
          (taxes (calculate-taxes usage-charge base-charge))
          (total-amount (+ base-charge usage-charge taxes)))
      
      (map-set billing-records { bill-id: bill-id }
        {
          customer-id: (get customer-id meter-data),
          meter-id: meter-id,
          billing-period-start: billing-period-start,
          billing-period-end: billing-period-end,
          usage-amount: usage,
          rate-applied: (get base-rate company-data),
          base-charge: base-charge,
          usage-charge: usage-charge,
          taxes: taxes,
          total-amount: total-amount,
          due-date: (+ billing-period-end u30),
          paid: false,
          payment-date: u0
        }
      )
      
      (var-set next-bill-id (+ bill-id u1))
      (ok {
        bill-id: bill-id,
        usage: usage,
        total-amount: total-amount,
        due-date: (+ billing-period-end u30)
      })
    )
  )
)

;; Process payment
(define-public (process-payment (bill-id uint) (payment-amount uint) (payment-method (string-ascii 50)))
  (let ((bill-data (unwrap! (map-get? billing-records { bill-id: bill-id }) ERR_BILLING_ERROR))
        (customer-data (unwrap! (map-get? customer-accounts { customer-id: (get customer-id bill-data) }) ERR_CUSTOMER_NOT_FOUND))
        (payment-id (var-get next-payment-id)))
    
    (asserts! (is-eq tx-sender (get owner customer-data)) ERR_UNAUTHORIZED)
    (asserts! (not (get paid bill-data)) ERR_ALREADY_PAID)
    (asserts! (>= payment-amount (get total-amount bill-data)) ERR_INVALID_PAYMENT)
    
    ;; Record payment
    (map-set payment-records { payment-id: payment-id }
      {
        customer-id: (get customer-id bill-data),
        bill-id: bill-id,
        payment-amount: payment-amount,
        payment-method: payment-method,
        payment-date: stacks-block-height,
        transaction-id: "blockchain-tx",
        status: "completed"
      }
    )
    
    ;; Mark bill as paid
    (map-set billing-records { bill-id: bill-id }
      {
        customer-id: (get customer-id bill-data),
        meter-id: (get meter-id bill-data),
        billing-period-start: (get billing-period-start bill-data),
        billing-period-end: (get billing-period-end bill-data),
        usage-amount: (get usage-amount bill-data),
        rate-applied: (get rate-applied bill-data),
        base-charge: (get base-charge bill-data),
        usage-charge: (get usage-charge bill-data),
        taxes: (get taxes bill-data),
        total-amount: (get total-amount bill-data),
        due-date: (get due-date bill-data),
        paid: true,
        payment-date: stacks-block-height
      }
    )
    
    ;; Update revenue counter
    (var-set total-revenue (+ (var-get total-revenue) payment-amount))
    (var-set next-payment-id (+ payment-id u1))
    
    (ok {
      payment-id: payment-id,
      amount-paid: payment-amount,
      overpayment: (- payment-amount (get total-amount bill-data))
    })
  )
)

;; Set up rate structure
(define-public (setup-rate-structure (company-id uint) (utility-type uint) (tier-1-limit uint) (tier-1-rate uint) (tier-2-limit uint) (tier-2-rate uint) (tier-3-rate uint))
  (let ((rate-id (var-get next-rate-id)))
    (asserts! (is-eq tx-sender CONTRACT_OWNER) ERR_UNAUTHORIZED)
    (asserts! (is-some (map-get? utility-companies { company-id: company-id })) ERR_INVALID_METER)
    
    (map-set rate-structures { rate-id: rate-id }
      {
        company-id: company-id,
        utility-type: utility-type,
        tier-1-limit: tier-1-limit,
        tier-1-rate: tier-1-rate,
        tier-2-limit: tier-2-limit,
        tier-2-rate: tier-2-rate,
        tier-3-rate: tier-3-rate,
        seasonal-adjustment: u100,
        effective-date: stacks-block-height
      }
    )
    
    (var-set next-rate-id (+ rate-id u1))
    (ok rate-id)
  )
)

;; Read-only functions

;; Get customer account
(define-read-only (get-customer-account (customer-id uint))
  (map-get? customer-accounts { customer-id: customer-id })
)

;; Get utility company
(define-read-only (get-utility-company (company-id uint))
  (map-get? utility-companies { company-id: company-id })
)

;; Get smart meter
(define-read-only (get-smart-meter (meter-id uint))
  (map-get? smart-meters { meter-id: meter-id })
)

;; Get billing record
(define-read-only (get-billing-record (bill-id uint))
  (map-get? billing-records { bill-id: bill-id })
)

;; Get meter reading
(define-read-only (get-meter-reading (reading-id uint))
  (map-get? meter-readings { reading-id: reading-id })
)

;; Get payment record
(define-read-only (get-payment-record (payment-id uint))
  (map-get? payment-records { payment-id: payment-id })
)

;; Get system statistics
(define-read-only (get-system-stats)
  {
    total-companies: (- (var-get next-company-id) u1),
    total-customers: (- (var-get next-customer-id) u1),
    total-meters: (- (var-get next-meter-id) u1),
    total-bills: (- (var-get next-bill-id) u1),
    total-revenue: (var-get total-revenue),
    total-payments: (- (var-get next-payment-id) u1)
  }
)

;; Get customer usage summary
(define-read-only (get-customer-usage-summary (customer-id uint))
  (match (map-get? customer-accounts { customer-id: customer-id })
    customer-data
      (some {
        customer-id: customer-id,
        account-active: (get active customer-data),
        auto-pay-enabled: (get auto-pay customer-data),
        account-created: (get created-at customer-data)
      })
    none
  )
)

