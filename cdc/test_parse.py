from cdc.consumer import parse


def test_parse_update_line():
    line = ("table public.task: UPDATE: id[bigint]:7 title[character varying]:'it''s a task' "
            "items[jsonb]:'[\"a\", \"b\"]' status[character varying]:'done' notified_at[timestamp with time zone]:null")
    table, op, row = parse(line)
    assert (table, op) == ("public.task", "UPDATE")
    assert row == {"id": 7, "title": "it's a task", "items": ["a", "b"], "status": "done", "notified_at": None}
