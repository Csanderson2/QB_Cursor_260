#!/usr/bin/env python3
"""
Upload the English .pptx clone to Google Drive and convert it to a Google Slides presentation.
Creates a new Google Slides doc in your Drive and prints its URL.

Prerequisites:
  1. Google Cloud project with Drive API enabled
  2. OAuth 2.0 credentials (Desktop app): download as credentials.json
  3. pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib

First run: browser opens for you to sign in and authorize; token is saved for next time.

Usage:
  python scripts/upload-pptx-to-google-slides.py [path/to/file.pptx]
  Default: Revenue Management - EN - For Google Slides.pptx in project root
"""
from pathlib import Path
import sys

SCRIPT_DIR = Path(__file__).resolve().parent
ROOT = SCRIPT_DIR.parent
DEFAULT_PPTX = ROOT / "Revenue Management - EN - For Google Slides.pptx"
SCOPES = ["https://www.googleapis.com/auth/drive.file"]
TOKEN_FILE = ROOT / ".google-drive-token.json"
CREDENTIALS_FILE = ROOT / "credentials.json"


def main():
    pptx_path = Path(sys.argv[1]) if len(sys.argv) > 1 else DEFAULT_PPTX
    if not pptx_path.is_file():
        print(f"Error: File not found: {pptx_path}")
        print("Usage: python upload-pptx-to-google-slides.py [path/to/file.pptx]")
        sys.exit(1)

    try:
        from google.oauth2.credentials import Credentials
        from google_auth_oauthlib.flow import InstalledAppFlow
        from google.auth.transport.requests import Request
        from googleapiclient.discovery import build
        from googleapiclient.http import MediaFileUpload
    except ImportError:
        print("Missing dependencies. Install with:")
        print("  pip install google-api-python-client google-auth-httplib2 google-auth-oauthlib")
        sys.exit(1)

    if not CREDENTIALS_FILE.is_file():
        print("OAuth credentials not found.")
        print("1. Go to https://console.cloud.google.com/")
        print("2. Create/select a project → APIs & Services → Enable 'Google Drive API'")
        print("3. Credentials → Create credentials → OAuth client ID")
        print("4. Application type: Desktop app; download JSON")
        print(f"5. Save the JSON as: {CREDENTIALS_FILE}")
        sys.exit(1)

    creds = None
    if TOKEN_FILE.is_file():
        creds = Credentials.from_authorized_user_file(str(TOKEN_FILE), SCOPES)
    if not creds or not creds.valid:
        if creds and creds.expired and creds.refresh_token:
            creds.refresh(Request())
        else:
            flow = InstalledAppFlow.from_client_secrets_file(str(CREDENTIALS_FILE), SCOPES)
            creds = flow.run_local_server(port=0)
        TOKEN_FILE.write_text(creds.to_json())

    service = build("drive", "v3", credentials=creds)
    name = pptx_path.stem
    file_metadata = {
        "name": name,
        "mimeType": "application/vnd.google-apps.presentation",
    }
    media = MediaFileUpload(str(pptx_path), mimetype="application/vnd.openxmlformats-officedocument.presentationml.presentation", resumable=True)
    print(f"Uploading '{pptx_path.name}' and converting to Google Slides...")
    file = service.files().create(body=file_metadata, media_body=media, fields="id,webViewLink").execute()
    file_id = file.get("id")
    link = file.get("webViewLink") or f"https://docs.google.com/presentation/d/{file_id}/edit"
    print(f"Done. Google Slides URL:\n{link}")
    return 0


if __name__ == "__main__":
    sys.exit(main() or 0)
