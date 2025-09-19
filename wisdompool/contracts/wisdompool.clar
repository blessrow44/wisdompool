;; Wisdom Pool - Decentralized Knowledge Marketplace
;; Features: Expert verification, consultation booking, course creation, reputation system, revenue sharing

;; Constants
(define-constant contract-owner tx-sender)
(define-constant err-unauthorized (err u100))
(define-constant err-expert-not-found (err u101))
(define-constant err-session-not-found (err u102))
(define-constant err-already-registered (err u103))
(define-constant err-insufficient-balance (err u104))
(define-constant err-invalid-rating (err u105))
(define-constant err-session-completed (err u106))
(define-constant err-time-conflict (err u107))
(define-constant err-max-capacity (err u108))
(define-constant err-not-verified (err u109))
(define-constant err-already-enrolled (err u110))
(define-constant err-course-full (err u111))
(define-constant err-paused (err u112))

;; Protocol Parameters
(define-constant platform-fee u500) ;; 5% platform fee
(define-constant verification-fee u50000000) ;; 50 STX verification fee
(define-constant min-session-duration u30) ;; 30 minutes minimum
(define-constant max-session-duration u480) ;; 8 hours maximum
(define-constant min-hourly-rate u10000000) ;; 10 STX minimum rate
(define-constant max-students-per-course u100)
(define-constant referral-bonus u200) ;; 2% referral bonus
(define-constant dispute-period u1008) ;; ~7 days dispute window
(define-constant expert-stake-amount u100000000) ;; 100 STX stake required
(define-constant rating-weight-factor u70) ;; 70% weight for ratings

;; Data Variables
(define-data-var expert-counter uint u0)
(define-data-var session-counter uint u0)
(define-data-var course-counter uint u0)
(define-data-var total-knowledge-hours uint u0)
(define-data-var total-earnings-distributed uint u0)
(define-data-var platform-treasury uint u0)
(define-data-var platform-paused bool false)

;; Data Maps
(define-map experts
    principal
    {
        name: (string-ascii 50),
        bio: (string-ascii 500),
        expertise: (list 5 (string-ascii 50)),
        hourly-rate: uint,
        total-sessions: uint,
        total-hours: uint,
        total-earned: uint,
        rating-sum: uint,
        rating-count: uint,
        is-verified: bool,
        verification-date: uint,
        stake-amount: uint,
        available-hours: (list 7 uint),
        profile-uri: (string-ascii 256)
    })

(define-map consultation-sessions
    uint ;; session-id
    {
        expert: principal,
        client: principal,
        topic: (string-ascii 200),
        duration-minutes: uint,
        rate-per-hour: uint,
        total-cost: uint,
        scheduled-time: uint,
        status: (string-ascii 20),
        client-rating: uint,
        expert-rating: uint,
        notes-uri: (string-ascii 256),
        recorded: bool
    })

(define-map courses
    uint ;; course-id
    {
        instructor: principal,
        title: (string-ascii 100),
        description: (string-ascii 500),
        price: uint,
        max-students: uint,
        enrolled-count: uint,
        total-lessons: uint,
        duration-weeks: uint,
        start-date: uint,
        category: (string-ascii 50),
        rating-average: uint,
        is-active: bool,
        materials-uri: (string-ascii 256)
    })

(define-map course-enrollments
    { course-id: uint, student: principal }
    {
        enrolled-at: uint,
        progress: uint,
        completed: bool,
        certified: bool,
        rating-given: uint,
        amount-paid: uint
    })

(define-map knowledge-tokens
    principal
    {
        balance: uint,
        earned: uint,
        spent: uint,
        last-earned: uint
    })

(define-map expert-availability
    { expert: principal, day: uint, hour: uint }
    {
        is-available: bool,
        is-booked: bool,
        session-id: (optional uint)
    })

(define-map referral-tracking
    principal ;; referrer
    {
        referred-experts: uint,
        referred-clients: uint,
        total-bonus-earned: uint,
        active-referrals: uint
    })

(define-map dispute-records
    uint ;; dispute-id
    {
        session-id: uint,
        initiator: principal,
        respondent: principal,
        reason: (string-ascii 200),
        status: (string-ascii 20),
        resolution: (string-ascii 500),
        created-at: uint,
        resolved-at: uint
    })

(define-map expert-specializations
    (string-ascii 50) ;; category
    (list 100 principal))

(define-map client-history
    principal
    {
        total-sessions: uint,
        total-courses: uint,
        total-spent: uint,
        favorite-experts: (list 10 principal),
        member-since: uint
    })

;; Private Functions
(define-private (calculate-platform-fee (amount uint))
    (/ (* amount platform-fee) u10000))

(define-private (calculate-session-cost (rate-per-hour uint) (duration-minutes uint))
    (/ (* rate-per-hour duration-minutes) u60))

(define-private (calculate-expert-rating (rating-sum uint) (rating-count uint))
    (if (is-eq rating-count u0)
        u0
        (/ (* rating-sum u100) rating-count)))

(define-private (update-expert-rating (expert principal) (new-rating uint))
    (match (map-get? experts expert)
        expert-data (map-set experts expert
                           (merge expert-data {
                               rating-sum: (+ (get rating-sum expert-data) new-rating),
                               rating-count: (+ (get rating-count expert-data) u1)
                           }))
        false))

(define-private (is-time-available (expert principal) (time-slot uint))
    ;; Simplified availability check
    true)

;; Read-only Functions
(define-read-only (get-expert (expert principal))
    (ok (map-get? experts expert)))

(define-read-only (get-session (session-id uint))
    (ok (map-get? consultation-sessions session-id)))

(define-read-only (get-course (course-id uint))
    (ok (map-get? courses course-id)))

(define-read-only (get-enrollment (course-id uint) (student principal))
    (ok (map-get? course-enrollments { course-id: course-id, student: student })))

(define-read-only (get-expert-rating (expert principal))
    (match (map-get? experts expert)
        expert-data (ok (calculate-expert-rating (get rating-sum expert-data) 
                                                 (get rating-count expert-data)))
        (err err-expert-not-found)))

(define-read-only (get-platform-stats)
    (ok {
        total-experts: (var-get expert-counter),
        total-sessions: (var-get session-counter),
        total-courses: (var-get course-counter),
        knowledge-hours: (var-get total-knowledge-hours),
        earnings-distributed: (var-get total-earnings-distributed),
        treasury: (var-get platform-treasury)
    }))

(define-read-only (get-knowledge-balance (user principal))
    (ok (default-to { balance: u0, earned: u0, spent: u0, last-earned: u0 }
                   (map-get? knowledge-tokens user))))

;; Public Functions
(define-public (register-expert (name (string-ascii 50))
                               (bio (string-ascii 500))
                               (expertise (list 5 (string-ascii 50)))
                               (hourly-rate uint)
                               (profile-uri (string-ascii 256)))
    (let ((existing (map-get? experts tx-sender)))
        ;; Validations
        (asserts! (is-none existing) err-already-registered)
        (asserts! (not (var-get platform-paused)) err-paused)
        (asserts! (>= hourly-rate min-hourly-rate) err-insufficient-balance)
        
        ;; Transfer stake
        (try! (stx-transfer? expert-stake-amount tx-sender (as-contract tx-sender)))
        
        ;; Register expert
        (map-set experts tx-sender {
            name: name,
            bio: bio,
            expertise: expertise,
            hourly-rate: hourly-rate,
            total-sessions: u0,
            total-hours: u0,
            total-earned: u0,
            rating-sum: u0,
            rating-count: u0,
            is-verified: false,
            verification-date: u0,
            stake-amount: expert-stake-amount,
            available-hours: (list u40 u40 u40 u40 u40 u20 u20),
            profile-uri: profile-uri
        })
        
        ;; Initialize knowledge tokens
        (map-set knowledge-tokens tx-sender {
            balance: u100,
            earned: u100,
            spent: u0,
            last-earned: burn-block-height
        })
        
        ;; Update counter
        (var-set expert-counter (+ (var-get expert-counter) u1))
        
        (ok true)))

(define-public (verify-expert (expert principal))
    (let ((expert-data (unwrap! (map-get? experts expert) err-expert-not-found)))
        ;; Admin only
        (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
        (asserts! (not (get is-verified expert-data)) err-already-registered)
        
        ;; Pay verification fee to expert as bonus
        (try! (stx-transfer? verification-fee (as-contract tx-sender) expert))
        
        ;; Update expert
        (map-set experts expert
                (merge expert-data {
                    is-verified: true,
                    verification-date: burn-block-height
                }))
        
        (ok true)))

(define-public (book-consultation (expert principal)
                                 (topic (string-ascii 200))
                                 (duration-minutes uint)
                                 (scheduled-time uint))
    (let ((expert-data (unwrap! (map-get? experts expert) err-expert-not-found))
          (session-id (+ (var-get session-counter) u1))
          (session-cost (calculate-session-cost (get hourly-rate expert-data) duration-minutes)))
        
        ;; Validations
        (asserts! (not (var-get platform-paused)) err-paused)
        (asserts! (get is-verified expert-data) err-not-verified)
        (asserts! (>= duration-minutes min-session-duration) err-insufficient-balance)
        (asserts! (<= duration-minutes max-session-duration) err-insufficient-balance)
        (asserts! (is-time-available expert scheduled-time) err-time-conflict)
        
        ;; Transfer payment
        (try! (stx-transfer? session-cost tx-sender (as-contract tx-sender)))
        
        ;; Create session
        (map-set consultation-sessions session-id {
            expert: expert,
            client: tx-sender,
            topic: topic,
            duration-minutes: duration-minutes,
            rate-per-hour: (get hourly-rate expert-data),
            total-cost: session-cost,
            scheduled-time: scheduled-time,
            status: "scheduled",
            client-rating: u0,
            expert-rating: u0,
            notes-uri: "",
            recorded: false
        })
        
        ;; Initialize client history if needed
        (match (map-get? client-history tx-sender)
            history (map-set client-history tx-sender
                           (merge history {
                               total-sessions: (+ (get total-sessions history) u1),
                               total-spent: (+ (get total-spent history) session-cost)
                           }))
            (map-set client-history tx-sender {
                total-sessions: u1,
                total-courses: u0,
                total-spent: session-cost,
                favorite-experts: (list),
                member-since: burn-block-height
            }))
        
        ;; Update counter
        (var-set session-counter session-id)
        (var-set platform-treasury (+ (var-get platform-treasury) session-cost))
        
        (ok session-id)))

(define-public (complete-session (session-id uint) (notes-uri (string-ascii 256)))
    (let ((session (unwrap! (map-get? consultation-sessions session-id) err-session-not-found))
          (expert-data (unwrap! (map-get? experts (get expert session)) err-expert-not-found)))
        
        ;; Validations
        (asserts! (is-eq tx-sender (get expert session)) err-unauthorized)
        (asserts! (is-eq (get status session) "scheduled") err-session-completed)
        
        ;; Calculate payments
        (let ((platform-cut (calculate-platform-fee (get total-cost session)))
              (expert-payment (- (get total-cost session) platform-cut)))
            
            ;; Transfer to expert
            (try! (as-contract (stx-transfer? expert-payment tx-sender (get expert session))))
            
            ;; Update session
            (map-set consultation-sessions session-id
                    (merge session {
                        status: "completed",
                        notes-uri: notes-uri
                    }))
            
            ;; Update expert stats
            (map-set experts (get expert session)
                    (merge expert-data {
                        total-sessions: (+ (get total-sessions expert-data) u1),
                        total-hours: (+ (get total-hours expert-data) (/ (get duration-minutes session) u60)),
                        total-earned: (+ (get total-earned expert-data) expert-payment)
                    }))
            
            ;; Award knowledge tokens
            (match (map-get? knowledge-tokens (get client session))
                tokens (map-set knowledge-tokens (get client session)
                             (merge tokens {
                                 balance: (+ (get balance tokens) u10),
                                 earned: (+ (get earned tokens) u10),
                                 last-earned: burn-block-height
                             }))
                true)
            
            ;; Update global stats
            (var-set total-knowledge-hours (+ (var-get total-knowledge-hours) 
                                             (/ (get duration-minutes session) u60)))
            (var-set total-earnings-distributed (+ (var-get total-earnings-distributed) expert-payment))
            (var-set platform-treasury (- (var-get platform-treasury) expert-payment))
            
            (ok true))))

(define-public (rate-session (session-id uint) (rating uint))
    (let ((session (unwrap! (map-get? consultation-sessions session-id) err-session-not-found)))
        
        ;; Validations
        (asserts! (is-eq (get status session) "completed") err-session-completed)
        (asserts! (or (is-eq tx-sender (get client session))
                     (is-eq tx-sender (get expert session))) err-unauthorized)
        (asserts! (and (>= rating u1) (<= rating u5)) err-invalid-rating)
        
        ;; Update rating based on who's rating
        (if (is-eq tx-sender (get client session))
            ;; Client rating expert
            (begin
                (map-set consultation-sessions session-id
                        (merge session { client-rating: rating }))
                (update-expert-rating (get expert session) rating))
            ;; Expert rating client
            (map-set consultation-sessions session-id
                    (merge session { expert-rating: rating })))
        
        (ok true)))

(define-public (create-course (title (string-ascii 100))
                             (description (string-ascii 500))
                             (price uint)
                             (max-students uint)
                             (total-lessons uint)
                             (duration-weeks uint)
                             (category (string-ascii 50))
                             (materials-uri (string-ascii 256)))
    (let ((expert-data (unwrap! (map-get? experts tx-sender) err-expert-not-found))
          (course-id (+ (var-get course-counter) u1)))
        
        ;; Validations
        (asserts! (not (var-get platform-paused)) err-paused)
        (asserts! (get is-verified expert-data) err-not-verified)
        (asserts! (<= max-students max-students-per-course) err-max-capacity)
        (asserts! (> price u0) err-insufficient-balance)
        
        ;; Create course
        (map-set courses course-id {
            instructor: tx-sender,
            title: title,
            description: description,
            price: price,
            max-students: max-students,
            enrolled-count: u0,
            total-lessons: total-lessons,
            duration-weeks: duration-weeks,
            start-date: (+ burn-block-height u1008),
            category: category,
            rating-average: u0,
            is-active: true,
            materials-uri: materials-uri
        })
        
        ;; Update counter
        (var-set course-counter course-id)
        
        (ok course-id)))

(define-public (enroll-course (course-id uint))
    (let ((course (unwrap! (map-get? courses course-id) err-session-not-found))
          (existing (map-get? course-enrollments { course-id: course-id, student: tx-sender })))
        
        ;; Validations
        (asserts! (not (var-get platform-paused)) err-paused)
        (asserts! (is-none existing) err-already-enrolled)
        (asserts! (get is-active course) err-session-completed)
        (asserts! (< (get enrolled-count course) (get max-students course)) err-course-full)
        
        ;; Transfer payment
        (try! (stx-transfer? (get price course) tx-sender (as-contract tx-sender)))
        
        ;; Create enrollment
        (map-set course-enrollments 
                { course-id: course-id, student: tx-sender }
                {
                    enrolled-at: burn-block-height,
                    progress: u0,
                    completed: false,
                    certified: false,
                    rating-given: u0,
                    amount-paid: (get price course)
                })
        
        ;; Update course
        (map-set courses course-id
                (merge course {
                    enrolled-count: (+ (get enrolled-count course) u1)
                }))
        
        ;; Update client history
        (match (map-get? client-history tx-sender)
            history (map-set client-history tx-sender
                           (merge history {
                               total-courses: (+ (get total-courses history) u1),
                               total-spent: (+ (get total-spent history) (get price course))
                           }))
            true)
        
        ;; Hold payment in treasury until course completion
        (var-set platform-treasury (+ (var-get platform-treasury) (get price course)))
        
        (ok true)))

(define-public (complete-course-lesson (course-id uint) (student principal))
    (let ((course (unwrap! (map-get? courses course-id) err-session-not-found))
          (enrollment (unwrap! (map-get? course-enrollments 
                                       { course-id: course-id, student: student })
                             err-not-verified)))
        
        ;; Only instructor can mark progress
        (asserts! (is-eq tx-sender (get instructor course)) err-unauthorized)
        
        ;; Update progress
        (let ((new-progress (+ (get progress enrollment) u1)))
            (map-set course-enrollments 
                    { course-id: course-id, student: student }
                    (merge enrollment {
                        progress: new-progress,
                        completed: (is-eq new-progress (get total-lessons course)),
                        certified: (is-eq new-progress (get total-lessons course))
                    }))
            
            ;; If course completed, release payment to instructor
            (if (is-eq new-progress (get total-lessons course))
                (let ((platform-cut (calculate-platform-fee (get amount-paid enrollment)))
                      (instructor-payment (- (get amount-paid enrollment) platform-cut)))
                    (try! (as-contract (stx-transfer? instructor-payment 
                                                     tx-sender 
                                                     (get instructor course))))
                    (var-set platform-treasury (- (var-get platform-treasury) instructor-payment))
                    (var-set total-earnings-distributed 
                            (+ (var-get total-earnings-distributed) instructor-payment)))
                false)
            
            (ok new-progress))))

(define-public (withdraw-stake)
    (let ((expert-data (unwrap! (map-get? experts tx-sender) err-expert-not-found)))
        ;; Can only withdraw if no active sessions
        (asserts! (is-eq (get total-sessions expert-data) u0) err-session-completed)
        
        ;; Return stake
        (try! (as-contract (stx-transfer? (get stake-amount expert-data) tx-sender tx-sender)))
        
        ;; Remove expert
        (map-delete experts tx-sender)
        (var-set expert-counter (- (var-get expert-counter) u1))
        
        (ok (get stake-amount expert-data))))

;; Admin Functions
(define-public (pause-platform)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
        (var-set platform-paused true)
        (ok true)))

(define-public (unpause-platform)
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
        (var-set platform-paused false)
        (ok true)))

(define-public (withdraw-treasury (amount uint))
    (begin
        (asserts! (is-eq tx-sender contract-owner) err-unauthorized)
        (asserts! (<= amount (var-get platform-treasury)) err-insufficient-balance)
        (try! (as-contract (stx-transfer? amount tx-sender contract-owner)))
        (var-set platform-treasury (- (var-get platform-treasury) amount))
        (ok amount)))