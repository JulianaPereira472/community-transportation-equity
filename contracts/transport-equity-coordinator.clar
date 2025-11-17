;; Transport Equity Coordinator
;; A decentralized platform for community transportation equity, ride coordination,
;; public transit advocacy, and accessibility improvements

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-owner-only (err u100))
(define-constant err-not-found (err u101))
(define-constant err-unauthorized (err u102))
(define-constant err-already-exists (err u103))
(define-constant err-invalid-input (err u104))
(define-constant err-not-driver (err u105))
(define-constant err-not-available (err u106))
(define-constant err-already-fulfilled (err u107))
(define-constant err-inactive (err u108))
(define-constant err-invalid-status (err u109))

;; Data Variables
(define-data-var ride-nonce uint u0)
(define-data-var driver-nonce uint u0)
(define-data-var campaign-nonce uint u0)
(define-data-var voucher-nonce uint u0)

;; Data Maps

;; Volunteer driver registry
(define-map drivers
    principal
    {
        verified: bool,
        service-area: (string-ascii 100),
        vehicle-capacity: uint,
        total-rides: uint,
        rating: uint,
        active: bool
    }
)

;; Ride requests
(define-map ride-requests
    uint
    {
        requester: principal,
        pickup-location: (string-ascii 200),
        destination: (string-ascii 200),
        requested-time: uint,
        passenger-count: uint,
        special-needs: (string-ascii 200),
        status: (string-ascii 20),
        fulfilled-by: (optional principal),
        created-at: uint
    }
)

;; Ride fulfillment records
(define-map ride-fulfillments
    uint
    {
        driver: principal,
        pickup-time: uint,
        dropoff-time: uint,
        distance: uint,
        completed: bool,
        rating: uint,
        notes: (string-ascii 300)
    }
)

;; Advocacy campaigns
(define-map advocacy-campaigns
    uint
    {
        organizer: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        goal: (string-ascii 200),
        target-authority: (string-ascii 100),
        supporters: uint,
        status: (string-ascii 20),
        created-at: uint,
        completed-at: (optional uint)
    }
)

;; Campaign supporters
(define-map campaign-supporters
    {campaign-id: uint, supporter: principal}
    {
        signed-at: uint,
        message: (string-ascii 300)
    }
)

;; Transportation vouchers
(define-map vouchers
    uint
    {
        recipient: principal,
        amount: uint,
        purpose: (string-ascii 100),
        issued-at: uint,
        expires-at: uint,
        redeemed: bool,
        redeemed-at: (optional uint)
    }
)

;; Community member records
(define-map member-records
    principal
    {
        rides-requested: uint,
        rides-received: uint,
        campaigns-supported: uint,
        vouchers-received: uint,
        joined-at: uint
    }
)

;; Accessibility reports
(define-map accessibility-reports
    {location: (string-ascii 200), reporter: principal}
    {
        issue-type: (string-ascii 100),
        description: (string-ascii 500),
        severity: uint,
        reported-at: uint,
        resolved: bool,
        resolved-at: (optional uint)
    }
)

;; Read-only functions

(define-read-only (get-driver (driver principal))
    (map-get? drivers driver)
)

(define-read-only (get-ride-request (ride-id uint))
    (map-get? ride-requests ride-id)
)

(define-read-only (get-ride-fulfillment (ride-id uint))
    (map-get? ride-fulfillments ride-id)
)

(define-read-only (get-campaign (campaign-id uint))
    (map-get? advocacy-campaigns campaign-id)
)

(define-read-only (get-campaign-support (campaign-id uint) (supporter principal))
    (map-get? campaign-supporters {campaign-id: campaign-id, supporter: supporter})
)

(define-read-only (get-voucher (voucher-id uint))
    (map-get? vouchers voucher-id)
)

(define-read-only (get-member-record (member principal))
    (map-get? member-records member)
)

(define-read-only (get-accessibility-report (location (string-ascii 200)) (reporter principal))
    (map-get? accessibility-reports {location: location, reporter: reporter})
)

(define-read-only (is-driver-verified (driver principal))
    (match (map-get? drivers driver)
        driver-data (ok (get verified driver-data))
        (ok false)
    )
)

(define-read-only (get-campaign-supporters-count (campaign-id uint))
    (match (map-get? advocacy-campaigns campaign-id)
        campaign-data (ok (get supporters campaign-data))
        err-not-found
    )
)

;; Public functions

;; Register as a volunteer driver
(define-public (register-driver (service-area (string-ascii 100)) (vehicle-capacity uint))
    (let
        (
            (driver tx-sender)
        )
        (asserts! (> (len service-area) u0) err-invalid-input)
        (asserts! (> vehicle-capacity u0) err-invalid-input)
        (asserts! (is-none (map-get? drivers driver)) err-already-exists)
        
        (map-set drivers driver {
            verified: false,
            service-area: service-area,
            vehicle-capacity: vehicle-capacity,
            total-rides: u0,
            rating: u50,
            active: true
        })
        
        (ok true)
    )
)

;; Update driver verification status
(define-public (verify-driver (driver principal) (verified bool))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (is-some (map-get? drivers driver)) err-not-found)
        
        (match (map-get? drivers driver)
            driver-data
                (ok (map-set drivers driver
                    (merge driver-data {verified: verified})))
            err-not-found
        )
    )
)

;; Create a ride request
(define-public (create-ride-request
    (pickup-location (string-ascii 200))
    (destination (string-ascii 200))
    (requested-time uint)
    (passenger-count uint)
    (special-needs (string-ascii 200)))
    (let
        (
            (ride-id (+ (var-get ride-nonce) u1))
            (requester tx-sender)
        )
        (asserts! (> (len pickup-location) u0) err-invalid-input)
        (asserts! (> (len destination) u0) err-invalid-input)
        (asserts! (> passenger-count u0) err-invalid-input)
        
        (map-set ride-requests ride-id {
            requester: requester,
            pickup-location: pickup-location,
            destination: destination,
            requested-time: requested-time,
            passenger-count: passenger-count,
            special-needs: special-needs,
            status: "pending",
            fulfilled-by: none,
            created-at: stacks-block-height
        })
        
        ;; Update or create member record
        (match (map-get? member-records requester)
            member-data
                (map-set member-records requester
                    (merge member-data
                        {rides-requested: (+ (get rides-requested member-data) u1)}))
            (map-set member-records requester {
                rides-requested: u1,
                rides-received: u0,
                campaigns-supported: u0,
                vouchers-received: u0,
                joined-at: stacks-block-height
            })
        )
        
        (var-set ride-nonce ride-id)
        (ok ride-id)
    )
)

;; Accept and fulfill a ride request
(define-public (accept-ride (ride-id uint))
    (let
        (
            (driver tx-sender)
        )
        (match (map-get? drivers driver)
            driver-data
                (begin
                    (asserts! (get verified driver-data) err-unauthorized)
                    (asserts! (get active driver-data) err-not-available)
                    
                    (match (map-get? ride-requests ride-id)
                        ride-data
                            (begin
                                (asserts! (is-eq (get status ride-data) "pending") err-already-fulfilled)
                                
                                ;; Update ride request
                                (map-set ride-requests ride-id
                                    (merge ride-data {
                                        status: "accepted",
                                        fulfilled-by: (some driver)
                                    }))
                                
                                ;; Update driver stats
                                (map-set drivers driver
                                    (merge driver-data
                                        {total-rides: (+ (get total-rides driver-data) u1)}))
                                
                                (ok true)
                            )
                        err-not-found
                    )
                )
            err-not-driver
        )
    )
)

;; Complete a ride
(define-public (complete-ride
    (ride-id uint)
    (pickup-time uint)
    (dropoff-time uint)
    (distance uint)
    (notes (string-ascii 300)))
    (let
        (
            (driver tx-sender)
        )
        (match (map-get? ride-requests ride-id)
            ride-data
                (begin
                    (asserts! (is-eq (get status ride-data) "accepted") err-invalid-status)
                    (asserts! (is-eq (get fulfilled-by ride-data) (some driver)) err-unauthorized)
                    
                    ;; Create fulfillment record
                    (map-set ride-fulfillments ride-id {
                        driver: driver,
                        pickup-time: pickup-time,
                        dropoff-time: dropoff-time,
                        distance: distance,
                        completed: true,
                        rating: u0,
                        notes: notes
                    })
                    
                    ;; Update ride status
                    (map-set ride-requests ride-id
                        (merge ride-data {status: "completed"}))
                    
                    ;; Update requester record
                    (match (map-get? member-records (get requester ride-data))
                        member-data
                            (begin
                                (map-set member-records (get requester ride-data)
                                    (merge member-data
                                        {rides-received: (+ (get rides-received member-data) u1)}))
                                true)
                        true
                    )
                    
                    (ok true)
                )
            err-not-found
        )
    )
)

;; Create advocacy campaign
(define-public (create-campaign
    (title (string-ascii 100))
    (description (string-ascii 500))
    (goal (string-ascii 200))
    (target-authority (string-ascii 100)))
    (let
        (
            (campaign-id (+ (var-get campaign-nonce) u1))
            (organizer tx-sender)
        )
        (asserts! (> (len title) u0) err-invalid-input)
        (asserts! (> (len description) u0) err-invalid-input)
        
        (map-set advocacy-campaigns campaign-id {
            organizer: organizer,
            title: title,
            description: description,
            goal: goal,
            target-authority: target-authority,
            supporters: u0,
            status: "active",
            created-at: stacks-block-height,
            completed-at: none
        })
        
        (var-set campaign-nonce campaign-id)
        (ok campaign-id)
    )
)

;; Support a campaign
(define-public (support-campaign (campaign-id uint) (message (string-ascii 300)))
    (let
        (
            (supporter tx-sender)
        )
        (match (map-get? advocacy-campaigns campaign-id)
            campaign-data
                (begin
                    (asserts! (is-eq (get status campaign-data) "active") err-inactive)
                    (asserts! (is-none (map-get? campaign-supporters {campaign-id: campaign-id, supporter: supporter})) err-already-exists)
                    
                    ;; Record support
                    (map-set campaign-supporters {campaign-id: campaign-id, supporter: supporter} {
                        signed-at: stacks-block-height,
                        message: message
                    })
                    
                    ;; Update campaign
                    (map-set advocacy-campaigns campaign-id
                        (merge campaign-data
                            {supporters: (+ (get supporters campaign-data) u1)}))
                    
                    ;; Update member record
                    (match (map-get? member-records supporter)
                        member-data
                            (map-set member-records supporter
                                (merge member-data
                                    {campaigns-supported: (+ (get campaigns-supported member-data) u1)}))
                        (map-set member-records supporter {
                            rides-requested: u0,
                            rides-received: u0,
                            campaigns-supported: u1,
                            vouchers-received: u0,
                            joined-at: stacks-block-height
                        })
                    )
                    
                    (ok true)
                )
            err-not-found
        )
    )
)

;; Issue transportation voucher
(define-public (issue-voucher
    (recipient principal)
    (amount uint)
    (purpose (string-ascii 100))
    (expires-at uint))
    (let
        (
            (voucher-id (+ (var-get voucher-nonce) u1))
        )
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        (asserts! (> amount u0) err-invalid-input)
        
        (map-set vouchers voucher-id {
            recipient: recipient,
            amount: amount,
            purpose: purpose,
            issued-at: stacks-block-height,
            expires-at: expires-at,
            redeemed: false,
            redeemed-at: none
        })
        
        ;; Update member record
        (match (map-get? member-records recipient)
            member-data
                (map-set member-records recipient
                    (merge member-data
                        {vouchers-received: (+ (get vouchers-received member-data) u1)}))
            (map-set member-records recipient {
                rides-requested: u0,
                rides-received: u0,
                campaigns-supported: u0,
                vouchers-received: u1,
                joined-at: stacks-block-height
            })
        )
        
        (var-set voucher-nonce voucher-id)
        (ok voucher-id)
    )
)

;; Redeem voucher
(define-public (redeem-voucher (voucher-id uint))
    (let
        (
            (redeemer tx-sender)
        )
        (match (map-get? vouchers voucher-id)
            voucher-data
                (begin
                    (asserts! (is-eq (get recipient voucher-data) redeemer) err-unauthorized)
                    (asserts! (not (get redeemed voucher-data)) err-already-fulfilled)
                    (asserts! (<= stacks-block-height (get expires-at voucher-data)) err-invalid-status)
                    
                    (map-set vouchers voucher-id
                        (merge voucher-data {
                            redeemed: true,
                            redeemed-at: (some stacks-block-height)
                        }))
                    
                    (ok true)
                )
            err-not-found
        )
    )
)

;; Report accessibility issue
(define-public (report-accessibility-issue
    (location (string-ascii 200))
    (issue-type (string-ascii 100))
    (description (string-ascii 500))
    (severity uint))
    (let
        (
            (reporter tx-sender)
        )
        (asserts! (> (len location) u0) err-invalid-input)
        (asserts! (> (len issue-type) u0) err-invalid-input)
        (asserts! (<= severity u10) err-invalid-input)
        
        (map-set accessibility-reports {location: location, reporter: reporter} {
            issue-type: issue-type,
            description: description,
            severity: severity,
            reported-at: stacks-block-height,
            resolved: false,
            resolved-at: none
        })
        
        (ok true)
    )
)

;; Resolve accessibility issue
(define-public (resolve-accessibility-issue (location (string-ascii 200)) (reporter principal))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-owner-only)
        
        (match (map-get? accessibility-reports {location: location, reporter: reporter})
            report-data
                (ok (map-set accessibility-reports {location: location, reporter: reporter}
                    (merge report-data {
                        resolved: true,
                        resolved-at: (some stacks-block-height)
                    })))
            err-not-found
        )
    )
)

;; Update driver active status
(define-public (update-driver-status (active bool))
    (match (map-get? drivers tx-sender)
        driver-data
            (ok (map-set drivers tx-sender
                (merge driver-data {active: active})))
        err-not-driver
    )
)

;; Close campaign
(define-public (close-campaign (campaign-id uint))
    (match (map-get? advocacy-campaigns campaign-id)
        campaign-data
            (begin
                (asserts! (is-eq tx-sender (get organizer campaign-data)) err-unauthorized)
                
                (ok (map-set advocacy-campaigns campaign-id
                    (merge campaign-data {
                        status: "closed",
                        completed-at: (some stacks-block-height)
                    })))
            )
        err-not-found
    )
)

