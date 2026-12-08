# Database tests

Each file checks the rules for one feature and rolls back (deletion_test
commits its setup, then cleans up). Run them against the local database:

```bash
docker exec -i supabase_db_shor psql -U postgres -d postgres -q < supabase/tests/services_test.sql
```

A passing file prints `ok: ...` lines and ends with `ALL ... CHECKS PASSED`.
