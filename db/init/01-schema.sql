-- Päkapiku Post: andmebaasi skeem (käivitub ainult esimesel käivitusel)
CREATE TABLE IF NOT EXISTS wishes (
    id          SERIAL PRIMARY KEY,
    child_name  VARCHAR(80)  NOT NULL,
    city        VARCHAR(80),
    wish        VARCHAR(500) NOT NULL,
    category    VARCHAR(30)  NOT NULL DEFAULT 'muu',
    status      VARCHAR(20)  NOT NULL DEFAULT 'uus'
                CHECK (status IN ('uus', 'töös', 'valmis')),
    served_by   VARCHAR(60),
    created_at  TIMESTAMPTZ  NOT NULL DEFAULT now(),
    updated_at  TIMESTAMPTZ  NOT NULL DEFAULT now()
);

CREATE INDEX IF NOT EXISTS idx_wishes_created ON wishes (created_at DESC);
CREATE INDEX IF NOT EXISTS idx_wishes_status  ON wishes (status);

INSERT INTO wishes (child_name, city, wish, category, status, served_by) VALUES
  ('Mari',  'Tallinn', 'Punane jalgratas korviga', 'mänguasjad', 'valmis', 'seed'),
  ('Jaan',  'Tartu',   'Lego tehnika komplekt',     'mänguasjad', 'töös',   'seed'),
  ('Liisa', 'Pärnu',   'Raamat tähtedest ja planeetidest', 'raamatud', 'uus', 'seed');
