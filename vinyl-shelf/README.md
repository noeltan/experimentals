# Noel's Vinyl Shelf

An iPhone-style browser for the record collection, served with a small API from Cloud Run.

- `index.html`: the whole page. It has a cover grid, record pages, Now Spinning with a play log, favourites, smart shelves and search. Signed-in users can also add records (from a photo, read by Claude), edit them and delete them. Favourites, plays and what's spinning are saved in the browser's local storage.
- `server.mjs`: serves the page and the API. The Google Sheet is the source of truth for records (see the comment at the top of the file).
- `records.json` and `art-overrides.json`: cover art for each record. The page also falls back to these when there's no API, so it still works on a static host, read-only.
- `DESIGN.md`: the UX review that the design follows.

On iPhone, open the site in Safari and use Share, Add to Home Screen to run it full screen.

## Deploy

```sh
gcloud run deploy vinyl-shelf --source vinyl-shelf --region asia-southeast1 --project experimentals-512612
```

A deploy keeps the service's existing environment variables, which hold the Google Sheet ID, the sign-in client ID, the allowed emails and Claude's federation settings. To roll back, send traffic to the previous revision:

```sh
gcloud run services update-traffic vinyl-shelf --to-revisions=REVISION=100 --region asia-southeast1 --project experimentals-512612
```
