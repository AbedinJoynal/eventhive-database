-- Query 1
SELECT
    b.id AS booking_id,
    u.name AS attendee_name,
    e.id AS event_id,
    e.title AS event_title,
    b.tickets_booked,
    b.total_price,
    b.status
FROM bookings AS b
INNER JOIN users AS u
    ON u.id = b.attendee_id
INNER JOIN events AS e
    ON e.id = b.event_id
ORDER BY b.id ASC;

-- Query 2
SELECT
    e.id AS event_id,
    e.title,
    e.category
FROM events AS e
WHERE NOT EXISTS (
    SELECT 1
    FROM bookings AS b
    WHERE b.event_id = e.id
)
ORDER BY e.id ASC;

-- Query 3
SELECT
    e.id AS event_id,
    e.title,
    e.available_seats,
    e.price
FROM events AS e
WHERE e.category = 'tech'
  AND e.available_seats > 0
  AND e.date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'
ORDER BY e.date ASC, e.id ASC;

-- Query 4
SELECT
    e.id AS event_id,
    e.title,
    COUNT(*) AS confirmed_bookings,
    SUM(b.tickets_booked) AS tickets_sold,
    SUM(b.total_price) AS revenue
FROM events AS e
INNER JOIN bookings AS b
    ON b.event_id = e.id
WHERE b.status = 'confirmed'
GROUP BY e.id, e.title
HAVING COUNT(*) > 2
ORDER BY revenue DESC, e.id ASC;