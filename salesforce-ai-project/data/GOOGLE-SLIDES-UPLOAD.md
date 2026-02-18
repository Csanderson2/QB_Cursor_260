# Turn the English .pptx into Google Slides

You have two options.

---

## Option 1: Upload manually (no setup)

1. Open [Google Drive](https://drive.google.com).
2. Click **New** → **File upload**.
3. Choose: **Revenue Management - EN - For Google Slides.pptx** (in the project folder).
4. After upload, right‑click the file → **Open with** → **Google Slides**.
5. Google converts it to a Slides presentation. Use **File → Save as Google Slides** if prompted, or it may already be editable in Slides.

---

## Option 2: Automated upload (Python script)

The script uploads the clone and converts it to Google Slides in one step.

### 1. Install dependencies

```bash
pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib
```

### 2. Get Google OAuth credentials

1. Go to [Google Cloud Console](https://console.cloud.google.com/).
2. Create or select a project.
3. **APIs & Services** → **Library** → search **Google Drive API** → **Enable**.
4. **APIs & Services** → **Credentials** → **Create credentials** → **OAuth client ID**.
5. If asked, configure the OAuth consent screen (External, add your email as test user).
6. Application type: **Desktop app**. Create and **download JSON**.
7. Save the JSON in the project root as: **`credentials.json`**.

### 3. Run the script

From the project root:

```bash
python scripts/upload-pptx-to-google-slides.py
```

Or with a specific file:

```bash
python scripts/upload-pptx-to-google-slides.py "Revenue Management - EN - For Google Slides.pptx"
```

The first run opens a browser for you to sign in and allow access. The script then uploads the .pptx and converts it to Google Slides and prints the new presentation URL.
