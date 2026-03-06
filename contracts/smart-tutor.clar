;; EduAI Smart Tutor Contract
;; Blockchain-based educational platform with AI-adaptive classroom tokens

;; Define the fungible token
(define-fungible-token eduai-token)

;; Constants
(define-constant CONTRACT-OWNER tx-sender)
(define-constant ERR-OWNER-ONLY (err u100))
(define-constant ERR-NOT-AUTHORIZED (err u101))
(define-constant ERR-INVALID-AMOUNT (err u102))
(define-constant ERR-INSUFFICIENT-BALANCE (err u103))
(define-constant ERR-COURSE-NOT-FOUND (err u104))
(define-constant ERR-ALREADY-ENROLLED (err u105))
(define-constant ERR-NOT-ENROLLED (err u106))
(define-constant ERR-INVALID-SCORE (err u107))
(define-constant ERR-LESSON-NOT-FOUND (err u108))
(define-constant ERR-ACHIEVEMENT-EXISTS (err u109))
(define-constant ERR-INVALID-DIFFICULTY (err u110))

;; Data Variables
(define-data-var token-name (string-ascii 32) "EduAI Token")
(define-data-var token-symbol (string-ascii 10) "EDUAI")
(define-data-var token-decimals uint u6)
(define-data-var next-course-id uint u1)
(define-data-var next-lesson-id uint u1)
(define-data-var next-achievement-id uint u1)

;; Course structure
(define-map courses
  { course-id: uint }
  {
    title: (string-ascii 100),
    description: (string-ascii 500),
    teacher: principal,
    reward-per-lesson: uint,
    completion-reward: uint,
    difficulty-level: uint,
    total-lessons: uint,
    is-active: bool,
    created-at: uint
  }
)

;; Lesson structure
(define-map lessons
  { lesson-id: uint }
  {
    course-id: uint,
    title: (string-ascii 100),
    content-hash: (string-ascii 64),
    reward-tokens: uint,
    difficulty: uint,
    prerequisites: (list 10 uint),
    is-active: bool
  }
)

;; Student enrollment tracking
(define-map student-enrollments
  { student: principal, course-id: uint }
  {
    enrolled-at: uint,
    progress: uint,
    total-score: uint,
    lessons-completed: uint,
    is-completed: bool,
    adaptive-level: uint
  }
)

;; Lesson completion tracking
(define-map lesson-completions
  { student: principal, lesson-id: uint }
  {
    completed-at: uint,
    score: uint,
    attempts: uint,
    time-spent: uint,
    tokens-earned: uint
  }
)

;; Achievement system
(define-map achievements
  { achievement-id: uint }
  {
    title: (string-ascii 50),
    description: (string-ascii 200),
    reward-tokens: uint,
    requirements: (string-ascii 100),
    badge-uri: (string-ascii 200)
  }
)

;; Student achievements
(define-map student-achievements
  { student: principal, achievement-id: uint }
  {
    earned-at: uint,
    tokens-received: uint
  }
)

;; Teacher authorization
(define-map authorized-teachers
  { teacher: principal }
  { authorized-at: uint }
)

;; Student performance metrics
(define-map student-metrics
  { student: principal }
  {
    total-tokens-earned: uint,
    courses-completed: uint,
    lessons-completed: uint,
    average-score: uint,
    streak-days: uint,
    last-activity: uint,
    adaptive-level: uint
  }
)

;; Peer help tracking
(define-map peer-help
  { helper: principal, helped: principal, lesson-id: uint }
  {
    help-type: (string-ascii 50),
    tokens-earned: uint,
    timestamp: uint
  }
)

;; Read-only functions

(define-read-only (get-name)
  (ok (var-get token-name))
)

(define-read-only (get-symbol)
  (ok (var-get token-symbol))
)

(define-read-only (get-decimals)
  (ok (var-get token-decimals))
)

(define-read-only (get-balance (who principal))
  (ok (ft-get-balance eduai-token who))
)

(define-read-only (get-total-supply)
  (ok (ft-get-supply eduai-token))
)

(define-read-only (get-course (course-id uint))
  (map-get? courses { course-id: course-id })
)

(define-read-only (get-lesson (lesson-id uint))
  (map-get? lessons { lesson-id: lesson-id })
)

(define-read-only (get-student-enrollment (student principal) (course-id uint))
  (map-get? student-enrollments { student: student, course-id: course-id })
)

(define-read-only (get-lesson-completion (student principal) (lesson-id uint))
  (map-get? lesson-completions { student: student, lesson-id: lesson-id })
)

(define-read-only (get-achievement (achievement-id uint))
  (map-get? achievements { achievement-id: achievement-id })
)

(define-read-only (get-student-achievement (student principal) (achievement-id uint))
  (map-get? student-achievements { student: student, achievement-id: achievement-id })
)

(define-read-only (get-student-metrics (student principal))
  (map-get? student-metrics { student: student })
)

(define-read-only (is-authorized-teacher (teacher principal))
  (is-some (map-get? authorized-teachers { teacher: teacher }))
)

;; Private functions

(define-private (mint-tokens (recipient principal) (amount uint))
  (ft-mint? eduai-token amount recipient)
)

(define-private (calculate-adaptive-reward (base-reward uint) (student-level uint) (lesson-difficulty uint))
  (let ((difficulty-multiplier (if (> lesson-difficulty student-level) u150 u100)))
    (/ (* base-reward difficulty-multiplier) u100)
  )
)

(define-private (update-student-metrics (student principal) (tokens-earned uint) (score uint))
  (let ((current-metrics (default-to 
    { total-tokens-earned: u0, courses-completed: u0, lessons-completed: u0, 
      average-score: u0, streak-days: u0, last-activity: u0, adaptive-level: u1 }
    (map-get? student-metrics { student: student }))))
    (map-set student-metrics { student: student }
      (merge current-metrics {
        total-tokens-earned: (+ (get total-tokens-earned current-metrics) tokens-earned),
        lessons-completed: (+ (get lessons-completed current-metrics) u1),
        last-activity: stacks-block-height,
        average-score: (/ (+ (* (get average-score current-metrics) (get lessons-completed current-metrics)) score) 
                         (+ (get lessons-completed current-metrics) u1))
      })
    )
  )
)

(define-private (check-achievement-eligibility (student principal))
  (let ((metrics (get-student-metrics student)))
    (match metrics
      student-data (begin
        ;; Check for "First Steps" achievement (first lesson completed)
        (if (and (is-eq (get lessons-completed student-data) u1)
                 (is-none (get-student-achievement student u1)))
          (match (award-achievement student u1) success true error false)
          true
        )
        ;; Check for "Dedicated Learner" achievement (10 lessons completed)
        (if (and (>= (get lessons-completed student-data) u10)
                 (is-none (get-student-achievement student u2)))
          (match (award-achievement student u2) success true error false)
          true
        )
        ;; Check for "High Achiever" achievement (average score >= 90)
        (if (and (>= (get average-score student-data) u90)
                 (is-none (get-student-achievement student u3)))
          (match (award-achievement student u3) success true error false)
          true
        )
      )
      true
    )
  )
)

;; Public functions

;; Authorization functions
(define-public (authorize-teacher (teacher principal))
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (map-set authorized-teachers { teacher: teacher } { authorized-at: stacks-block-height })
    (ok true)
  )
)

;; Course management functions
(define-public (create-course (title (string-ascii 100)) (description (string-ascii 500)) 
                             (reward-per-lesson uint) (completion-reward uint) (difficulty-level uint))
  (let ((course-id (var-get next-course-id)))
    (asserts! (is-authorized-teacher tx-sender) ERR-NOT-AUTHORIZED)
    (asserts! (and (> reward-per-lesson u0) (> completion-reward u0)) ERR-INVALID-AMOUNT)
    (asserts! (and (>= difficulty-level u1) (<= difficulty-level u5)) ERR-INVALID-DIFFICULTY)
    
    (map-set courses { course-id: course-id }
      {
        title: title,
        description: description,
        teacher: tx-sender,
        reward-per-lesson: reward-per-lesson,
        completion-reward: completion-reward,
        difficulty-level: difficulty-level,
        total-lessons: u0,
        is-active: true,
        created-at: stacks-block-height
      }
    )
    (var-set next-course-id (+ course-id u1))
    (ok course-id)
  )
)

(define-public (create-lesson (course-id uint) (title (string-ascii 100)) (content-hash (string-ascii 64))
                             (reward-tokens uint) (difficulty uint) (prerequisites (list 10 uint)))
  (let ((lesson-id (var-get next-lesson-id))
        (course-data (unwrap! (get-course course-id) ERR-COURSE-NOT-FOUND)))
    (asserts! (is-eq tx-sender (get teacher course-data)) ERR-NOT-AUTHORIZED)
    (asserts! (> reward-tokens u0) ERR-INVALID-AMOUNT)
    (asserts! (and (>= difficulty u1) (<= difficulty u5)) ERR-INVALID-DIFFICULTY)
    
    (map-set lessons { lesson-id: lesson-id }
      {
        course-id: course-id,
        title: title,
        content-hash: content-hash,
        reward-tokens: reward-tokens,
        difficulty: difficulty,
        prerequisites: prerequisites,
        is-active: true
      }
    )
    
    ;; Update course lesson count
    (map-set courses { course-id: course-id }
      (merge course-data { total-lessons: (+ (get total-lessons course-data) u1) })
    )
    
    (var-set next-lesson-id (+ lesson-id u1))
    (ok lesson-id)
  )
)

;; Student enrollment functions
(define-public (enroll-in-course (course-id uint))
  (let ((course-data (unwrap! (get-course course-id) ERR-COURSE-NOT-FOUND)))
    (asserts! (get is-active course-data) ERR-COURSE-NOT-FOUND)
    (asserts! (is-none (get-student-enrollment tx-sender course-id)) ERR-ALREADY-ENROLLED)
    
    (map-set student-enrollments { student: tx-sender, course-id: course-id }
      {
        enrolled-at: stacks-block-height,
        progress: u0,
        total-score: u0,
        lessons-completed: u0,
        is-completed: false,
        adaptive-level: u1
      }
    )
    (ok true)
  )
)

(define-public (complete-lesson (lesson-id uint) (score uint) (time-spent uint))
  (let ((lesson-data (unwrap! (get-lesson lesson-id) ERR-LESSON-NOT-FOUND))
        (course-id (get course-id lesson-data))
        (enrollment (unwrap! (get-student-enrollment tx-sender course-id) ERR-NOT-ENROLLED)))
    
    (asserts! (<= score u100) ERR-INVALID-SCORE)
    (asserts! (is-none (get-lesson-completion tx-sender lesson-id)) (err u112)) ;; Already completed
    
    (let ((adaptive-reward (calculate-adaptive-reward 
                           (get reward-tokens lesson-data) 
                           (get adaptive-level enrollment)
                           (get difficulty lesson-data)))
          (attempts u1))
      
      ;; Record lesson completion
      (map-set lesson-completions { student: tx-sender, lesson-id: lesson-id }
        {
          completed-at: stacks-block-height,
          score: score,
          attempts: attempts,
          time-spent: time-spent,
          tokens-earned: adaptive-reward
        }
      )
      
      ;; Update enrollment progress
      (map-set student-enrollments { student: tx-sender, course-id: course-id }
        (merge enrollment {
          progress: (+ (get progress enrollment) u1),
          total-score: (+ (get total-score enrollment) score),
          lessons-completed: (+ (get lessons-completed enrollment) u1)
        })
      )
      
      ;; Mint tokens as reward
      (try! (mint-tokens tx-sender adaptive-reward))
      
      ;; Update student metrics
      (update-student-metrics tx-sender adaptive-reward score)
      
      ;; Check for achievements
      (check-achievement-eligibility tx-sender)
      
      (ok adaptive-reward)
    )
  )
)

;; Achievement system
(define-public (create-achievement (title (string-ascii 50)) (description (string-ascii 200))
                                  (reward-tokens uint) (requirements (string-ascii 100)) (badge-uri (string-ascii 200)))
  (let ((achievement-id (var-get next-achievement-id)))
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    (asserts! (> reward-tokens u0) ERR-INVALID-AMOUNT)
    
    (map-set achievements { achievement-id: achievement-id }
      {
        title: title,
        description: description,
        reward-tokens: reward-tokens,
        requirements: requirements,
        badge-uri: badge-uri
      }
    )
    
    (var-set next-achievement-id (+ achievement-id u1))
    (ok achievement-id)
  )
)

(define-private (award-achievement (student principal) (achievement-id uint))
  (let ((achievement-data (unwrap! (get-achievement achievement-id) ERR-LESSON-NOT-FOUND)))
    (asserts! (is-none (get-student-achievement student achievement-id)) ERR-ACHIEVEMENT-EXISTS)
    
    (map-set student-achievements { student: student, achievement-id: achievement-id }
      {
        earned-at: stacks-block-height,
        tokens-received: (get reward-tokens achievement-data)
      }
    )
    
    (try! (mint-tokens student (get reward-tokens achievement-data)))
    (ok true)
  )
)

;; Peer learning functions
(define-public (help-peer (helped-student principal) (lesson-id uint) (help-type (string-ascii 50)))
  (let ((lesson-data (unwrap! (get-lesson lesson-id) ERR-LESSON-NOT-FOUND))
        (helper-tokens u25)) ;; Fixed reward for helping
    
    (asserts! (not (is-eq tx-sender helped-student)) (err u113)) ;; Cannot help yourself
    
    (map-set peer-help { helper: tx-sender, helped: helped-student, lesson-id: lesson-id }
      {
        help-type: help-type,
        tokens-earned: helper-tokens,
        timestamp: stacks-block-height
      }
    )
    
    (try! (mint-tokens tx-sender helper-tokens))
    (ok helper-tokens)
  )
)

;; Token transfer function
(define-public (transfer (amount uint) (from principal) (to principal) (memo (optional (buff 34))))
  (begin
    (asserts! (or (is-eq tx-sender from) (is-eq contract-caller from)) ERR-NOT-AUTHORIZED)
    (ft-transfer? eduai-token amount from to)
  )
)

;; Initialize default achievements
(define-public (initialize-achievements)
  (begin
    (asserts! (is-eq tx-sender CONTRACT-OWNER) ERR-OWNER-ONLY)
    
    ;; Create default achievements
    (try! (create-achievement "First Steps" "Complete your first lesson" u50 "Complete 1 lesson" "https://badges.eduai.com/first-steps"))
    (try! (create-achievement "Dedicated Learner" "Complete 10 lessons" u200 "Complete 10 lessons" "https://badges.eduai.com/dedicated-learner"))
    (try! (create-achievement "High Achiever" "Maintain 90% average score" u300 "Average score >= 90%" "https://badges.eduai.com/high-achiever"))
    
    (ok true)
  )
)

;; title: smart-tutor
;; version:
;; summary:
;; description:

;; traits
;;

;; token definitions
;;

;; constants
;;

;; data vars
;;

;; data maps
;;

;; public functions
;;

;; read only functions
;;

;; private functions
;;

