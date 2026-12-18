# EventHive — Database Design & SQL Queries

PostgreSQL schema design, ERD, and SQL reports for **EventHive** (Batch 8 · Assignment 3).

## Project Overview

EventHive is a PostgreSQL ticketing database where organizers publish events and users book one or more seats per reservation. The schema and queries are built around two reporting goals: finding events with zero booking history and calculating ticket sales and revenue for popular events while accounting for multi-ticket bookings, price changes, and seat-restoring cancellations.

## Design Considerations

- **Booking-time price snapshots:** Event ticket prices can change over time, so `bookings.total_price` stores `tickets_booked * events.price` at the moment of booking. Later price updates on an event do not alter past booking totals.
- **Cancellations without losing history:** Cancelling a booking updates `status` from `'confirmed'` to `'cancelled'` and adds `tickets_booked` back to `events.available_seats` instead of deleting the row. Full history stays intact while sales and revenue reports filter strictly for `'confirmed'` bookings.
- **Roles and self-booking protection:** Both `'attendee'` and `'organizer'` accounts live in `users` and can book tickets, with one restriction: organizers cannot book tickets for events they run themselves.
- **Duplicate event titles:** Separate sessions or cities can share a name (such as two *SQL Bootcamp* events), so `events.title` is non-unique and grouped reports aggregate by `events.id` alongside `events.title`.
- **Timezone-aware timestamps:** Using `timestamptz` for `events.date`, `created_at`, and `updated_at` keeps Dhaka (`UTC+06:00`) cutoff checks consistent regardless of server timezone, with `updated_at` refreshing on every row update.

## Table Attributes

Every field in all three tables is required (`NOT NULL`). Each table uses an auto-incrementing `id` (`serial`) primary key and automatically populates `created_at` and `updated_at`.

### 1. users

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `id` | `serial` | `PK`, `NOT NULL` | User ID |
| `name` | `varchar(150)` | `NOT NULL` | Full name |
| `email` | `varchar(254)` | `NOT NULL`, `UNIQUE` | Unique login email |
| `password` | `text` | `NOT NULL` | Hashed password |
| `role` | `varchar(20)` | `NOT NULL`, `DEFAULT 'attendee'`, `CHECK (role IN ('attendee', 'organizer'))` | User role |
| `created_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Row creation time |
| `updated_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Last update time (refreshes on change) |

### 2. events

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `id` | `serial` | `PK`, `NOT NULL` | Event ID |
| `title` | `varchar(200)` | `NOT NULL` | Event title (can repeat across events) |
| `description` | `text` | `NOT NULL` | Event details |
| `category` | `varchar(100)` | `NOT NULL` | Category (`tech`, `music`, `workshop`, etc.) |
| `date` | `timestamptz` | `NOT NULL` | Start date and time |
| `location` | `varchar(150)` | `NOT NULL` | Venue city or `Online` |
| `total_seats` | `int` | `NOT NULL`, `CHECK (total_seats > 0)` | Total seat capacity |
| `available_seats` | `int` | `NOT NULL`, `CHECK (available_seats >= 0 AND available_seats <= total_seats)` | Remaining seats (starts equal to `total_seats`) |
| `price` | `decimal(10,2)` | `NOT NULL`, `CHECK (price >= 0)` | Ticket price (`0.00` allowed for free events) |
| `organizer_id` | `int` | `FK -> users.id`, `NOT NULL` | Organizer running the event (`role = 'organizer'`) |
| `created_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Row creation time |
| `updated_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Last update time (refreshes on change) |

### 3. bookings

| Column | Type | Constraints | Description |
| --- | --- | --- | --- |
| `id` | `serial` | `PK`, `NOT NULL` | Booking ID |
| `event_id` | `int` | `FK -> events.id`, `NOT NULL` | Booked event |
| `attendee_id` | `int` | `FK -> users.id`, `NOT NULL` | User booking tickets (`attendee_id != organizer_id`) |
| `tickets_booked` | `int` | `NOT NULL`, `CHECK (tickets_booked >= 1)` | Seats reserved (rejected if above `available_seats`) |
| `total_price` | `decimal(10,2)` | `NOT NULL`, `CHECK (total_price >= 0)` | `tickets_booked * price` saved at booking time |
| `status` | `varchar(20)` | `NOT NULL`, `DEFAULT 'confirmed'`, `CHECK (status IN ('confirmed', 'cancelled'))` | Booking status |
| `created_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Row creation time |
| `updated_at` | `timestamptz` | `NOT NULL`, `DEFAULT current_timestamp` | Last update time (refreshes on change) |

There is no composite unique constraint on `(event_id, attendee_id)`, so the same user can book an event multiple times. Confirming a booking deducts `tickets_booked` from `available_seats`, and cancelling restores those seats.

## Table Relationships (1:N / N:1)

| Relationship | Forward | Reverse | Foreign Key | How to Read It |
| --- | :---: | :---: | --- | --- |
| User organizes events | `1:N` | `N:1` | `events.organizer_id -> users.id` | One organizer can run zero or more events; each event has one organizer. |
| User makes bookings | `1:N` | `N:1` | `bookings.attendee_id -> users.id` | One user can make zero or more bookings; each booking belongs to one user. |
| Event receives bookings | `1:N` | `N:1` | `bookings.event_id -> events.id` | One event can receive zero or more bookings; each booking is for one event. |

Attendance is many-to-many (`M:N`): a user can attend many events, and an event can have many attendees. This is modeled through `bookings` using **User makes bookings** and **Event receives bookings**, kept separate from **User organizes events**.

## Entity Relationship Diagram (ERD)

- **DrawSQL Link:** [View EventHive ERD](https://drawsql.app/teams/md-joynal/diagrams/eventhive-erd)

## Query Explanations

### Query 1 — Booking History

- **Columns:** `booking_id`, `attendee_name`, `event_id`, `event_title`, `tickets_booked`, `total_price`, `status`
- **Logic:** Uses `INNER JOIN` across `bookings`, `users` (`u.id = b.attendee_id`), and `events` (`e.id = b.event_id`). Joining `users` on `attendee_id` returns the buyer even when an organizer books someone else's event. Cancelled bookings are included alongside their saved `total_price`, ordered by `b.id ASC`.

### Query 2 — Events with No Booking History

- **Columns:** `event_id`, `title`, `category`
- **Logic:** Uses `WHERE NOT EXISTS` against `bookings` (`b.event_id = e.id`) and sorts by `e.id ASC`. Leaving `status` unfiltered inside the subquery ensures events with only cancelled bookings still count as having booking history and are excluded.

### Query 3 — Available Tech Events

- **Columns:** `event_id`, `title`, `available_seats`, `price`
- **Logic:** Filters `events` with `WHERE` and `AND` for `category = 'tech'`, `available_seats > 0`, and `date >= TIMESTAMPTZ '2027-02-01 09:00:00+06'`, then sorts with `ORDER BY e.date ASC, e.id ASC` to include events starting right at the Dhaka cutoff.

### Query 4 — Ticket Sales and Revenue

- **Columns:** `event_id`, `title`, `confirmed_bookings`, `tickets_sold`, `revenue`
- **Logic:** Joins `events` with `bookings` and filters `WHERE b.status = 'confirmed'` before grouping so cancelled rows do not count toward sales or revenue. Groups by `e.id, e.title` to keep same-title events separate, keeps events with `HAVING COUNT(*) > 2`, aggregates via `COUNT(*)` and `SUM()`, and sorts by `revenue DESC, e.id ASC`.

## Viva Videos

**Full Viva Folder:** [Watch All Viva Videos](https://drive.google.com/drive/folders/19Lj-sc4ig8Wx33AcQPj2hG3Z6XTxPePj?usp=sharing)

- **Question 1 — Primary Keys:** [Watch Question 1](https://drive.google.com/file/d/13B0Xt16xap4EUt7nbs1wrZsPyBpwfUM-/view?usp=sharing)
- **Question 2 — Foreign Keys:** [Watch Question 2](https://drive.google.com/file/d/1ldSZdveJk9xJGJuWZsLGjriJVLRlVc-u/view?usp=sharing)
- **Question 3 — Filtering (WHERE vs HAVING):** [Watch Question 3](https://drive.google.com/file/d/1zyVu6MBcwaAPV5Tchqyahw8b5hPDOG7A/view?usp=sharing)
- **Question 4 — Joins (INNER JOIN vs LEFT JOIN):** [Watch Question 4](https://drive.google.com/file/d/1VngQHfCOzBQQCAghsQWhfxRlx1G0psaj/view?usp=sharing)

## Conclusion

Storing booking-time price snapshots and keeping cancelled bookings as status changes rather than deleted rows lets EventHive track live seat availability without losing historical data. With those rules in the schema, the four SQL reports handle price updates, duplicate event titles, and cancellations cleanly.
