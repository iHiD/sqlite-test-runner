SELECT move();
SELECT 'hello';
-- A query runs move() once for each row it reads.
SELECT move() FROM generate_series(1, 2);
WITH RECURSIVE steps(step) AS (
    SELECT NULL
    UNION ALL
    SELECT
        CASE
            WHEN can_move() THEN move()
            ELSE turn_left()
        END
    FROM steps
)
SELECT count(*) FROM steps;
SELECT 'never printed';
