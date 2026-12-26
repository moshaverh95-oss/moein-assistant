#!/usr/bin/env python3
"""Build a searchable offline corpus from public mirrors of Iranian statutes.

The downloaded text is preserved verbatim as far as the HTML source permits.
Every record carries a source URL and an explicit verification warning. The
app must not present a mirror as an official gazette copy.
"""
from __future__ import annotations

import json
import re
import sys
import time
from datetime import datetime, timezone
from pathlib import Path
from urllib.parse import urlparse

import requests
from bs4 import BeautifulSoup

ROOT = Path(__file__).resolve().parents[1]
TARGET = ROOT / "assets" / "knowledge" / "legal_sources_fa.json"
USER_AGENT = "MOEIN-ASSISTANT-Legal-Corpus-Build/1.0 (offline indexing; contact: project repository)"

SOURCES = [
    {
        "law_id": "direct_tax",
        "title": "قانون مالیات‌های مستقیم",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D9%85%D8%A7%D9%84%D9%8A%D8%A7%D8%AA-%D9%87%D8%A7%D9%8A-%D9%85%D8%B3%D8%AA%D9%82%D9%8A%D9%85-%D9%85%D8%B5%D9%88%D8%A8-1366-%D8%A8%D8%A7-%D8%A7%D8%B5%D9%84%D8%A7%D8%AD/",
        "fallbacks": ["https://gzita.com/law/tax/txs5000060569"],
        "official": "https://qavanin.ir/",
        "min_articles": 100,
        "enactment": "۱۳۶۶/۱۲/۰۳",
    },
    {
        "law_id": "vat",
        "title": "قانون مالیات بر ارزش افزوده",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D9%85%D8%A7%D9%84%DB%8C%D8%A7%D8%AA-%D8%A8%D8%B1-%D8%A7%D8%B1%D8%B2%D8%B4-%D8%A7%D9%81%D8%B2%D9%88%D8%AF%D9%87-2/",
        "fallbacks": ["https://dadyar.org/library/laws/value-added-tax-law-1400"],
        "official": "https://qavanin.ir/",
        "min_articles": 40,
        "enactment": "۱۴۰۰/۰۳/۰۲",
    },
    {
        "law_id": "pos_taxpayers",
        "title": "قانون پایانه‌های فروشگاهی و سامانه مؤدیان",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D9%BE%D8%A7%DB%8C%D8%A7%D9%86%D9%87%E2%80%8C%D9%87%D8%A7%DB%8C-%D9%81%D8%B1%D9%88%D8%B4%DA%AF%D8%A7%D9%87%DB%8C-%D9%88-%D8%B3%D8%A7%D9%85%D8%A7%D9%86%D9%87-%D9%85%D8%A4/",
        "fallbacks": ["https://law-ir.ir/law/cat/1769/"],
        "official": "https://qavanin.ir/",
        "min_articles": 20,
        "enactment": "۱۳۹۸/۰۷/۲۱",
    },
    {
        "law_id": "labor",
        "title": "قانون کار جمهوری اسلامی ایران",
        "url": "https://haghparvar.ir/laws/labor-law",
        "fallbacks": [],
        "official": "https://qavanin.ir/",
        "min_articles": 180,
        "enactment": "۱۳۶۹/۰۸/۲۹",
    },
    {
        "law_id": "social_security",
        "title": "قانون تأمین اجتماعی",
        "url": "https://bidbarg.net/regulation/tamin/",
        "fallbacks": [],
        "official": "https://law.tamin.ir/",
        "min_articles": 90,
        "enactment": "۱۳۵۴/۰۴/۰۳",
    },
    {
        "law_id": "taxpayer_facilitation",
        "title": "قانون تسهیل تکالیف مؤدیان جهت اجرای قانون پایانه‌های فروشگاهی و سامانه مؤدیان",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D8%AA%D8%B3%D9%87%DB%8C%D9%84-%D8%AA%DA%A9%D8%A7%D9%84%DB%8C%D9%81-%D9%85%D8%A4%D8%AF%DB%8C%D8%A7%D9%86-%D8%AC%D9%87%D8%AA-%D8%A7%D8%AC%D8%B1%D8%A7%DB%8C-%D9%82/",
        "fallbacks": ["https://iranlawyershome.com/قانون-تسهیل-تکالیف-مؤدیان-جهت-اجرای-قانون-پایانه-های-فروشگاهی-و-سامانه-مؤدیان-263126"],
        "official": "https://qavanin.ir/",
        "min_articles": 1,
        "enactment": "۱۴۰۲/۰۸/۲۳",
    },
    {
        "law_id": "vat_interpretation_1404",
        "title": "قانون تفسیر جزء ۱۳ بند ب ماده ۹ قانون مالیات بر ارزش افزوده",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D8%AA%D9%81%D8%B3%DB%8C%D8%B1-%D8%AC%D8%B2%D8%A1-%DB%B1%DB%B3-%D8%A8%D9%86%D8%AF-%D8%A8-%D9%85%D8%A7%D8%AF%D9%87-%DB%B9-%D9%82%D8%A7%D9%86%D9%88%D9%86/",
        "fallbacks": ["https://iranlawyershome.com/قانون-تفسیر-جزء-13-بند-ب-ماده-9-قانون-مالی"],
        "official": "https://qavanin.ir/",
        "min_articles": 1,
        "enactment": "۱۴۰۴/۰۲/۰۳",
    },
    {
        "law_id": "capital_gains_amendment",
        "title": "قانون مالیات بر سوداگری و سفته‌بازی",
        "url": "https://www.ekhtebar.ir/%D9%82%D8%A7%D9%86%D9%88%D9%86-%D9%85%D8%A7%D9%84%DB%8C%D8%A7%D8%AA-%D8%A8%D8%B1-%D8%B3%D9%88%D8%AF%D8%A7%DA%AF%D8%B1%DB%8C-%D9%88-%D8%B3%D9%81%D8%AA%D9%87%D8%A8%D8%A7%D8%B2%DB%8C/",
        "fallbacks": [],
        "official": "https://qavanin.ir/",
        "min_articles": 10,
        "enactment": "۱۴۰۴/۰۴/۰۸",
    },
]

ARTICLE_START = re.compile(
    r"(?m)^\s*(?:ماده|مادۀ)\s*([0-9۰-۹٠-٩]+(?:\s*مکرر)?)\s*[-–—ـ:]?"
)
DIGITS = str.maketrans("۰۱۲۳۴۵۶۷۸۹٠١٢٣٤٥٦٧٨٩", "01234567890123456789")


def clean_text(value: str) -> str:
    value = value.replace("\u200c", " ").replace("\u200f", "").replace("\u200e", "")
    value = re.sub(r"[ \t]+", " ", value)
    value = re.sub(r"\n[ \t]*\n+", "\n", value)
    return value.strip()


def extract_main_text(html: str) -> str:
    soup = BeautifulSoup(html, "html.parser")
    for node in soup(["script", "style", "noscript", "nav", "footer", "header", "form"]):
        node.decompose()

    candidates = []
    for selector in ("article", "main", ".entry-content", ".post-content", ".content", "#content"):
        candidates.extend(soup.select(selector))

    if not candidates:
        candidates = [soup.body or soup]

    best = max(candidates, key=lambda node: len(node.get_text(" ", strip=True)))
    blocks = []
    for node in best.find_all(["h1", "h2", "h3", "h4", "p", "li"], recursive=True):
        text = clean_text(node.get_text(" ", strip=True))
        if text and (not blocks or text != blocks[-1]):
            blocks.append(text)

    combined = "\n".join(blocks)
    if len(combined) < 1500:
        combined = best.get_text("\n", strip=True)
    return clean_text(combined)


def split_articles(text: str, source: dict, retrieved: str) -> list[dict]:
    matches = list(ARTICLE_START.finditer(text))
    documents = []
    if not matches:
        raw = clean_text(text)
        if len(raw) < 150:
            return documents
        documents.append({
            "document_id": f"{source['law_id']}:article:واحد",
            "law_id": source["law_id"],
            "title_fa": source["title"],
            "article_number": "واحد",
            "body_fa": raw,
            "status_fa": "متن سند تفسیری/قانون تک‌ماده‌ای از بازنشر گردآوری شده؛ برای استناد قطعی با منبع رسمی تطبیق شود.",
            "source_url": source.get("resolved_url", source["url"]),
            "official_source_url": source["official"],
            "enactment_date": source["enactment"],
            "source_retrieved_at": retrieved,
            "source_domain": urlparse(source.get("resolved_url", source["url"])).netloc,
            "document_type": "statute_or_interpretation",
            "verification": "mirror_text_pending_official_validation",
        })
        return documents

    for index, match in enumerate(matches):
        start = match.start()
        end = matches[index + 1].start() if index + 1 < len(matches) else len(text)
        raw = clean_text(text[start:end])
        number = match.group(1).translate(DIGITS).replace(" ", "")
        if len(raw) < 20:
            continue
        # Keep the exact article text; do not silently summarize or rewrite law.
        amended = bool(re.search(r"(اصلاحی|الحاقی|منسوخه|نسخ شده)", raw[:180]))
        status = (
            "متن گردآوری‌شده از نسخه تنقیحی/بازنشر؛ نشانگر اصلاح یا الحاق در متن منبع وجود دارد. "
            "برای استناد قطعی، وضعیت روز در منبع رسمی کنترل شود."
            if amended else
            "متن گردآوری‌شده از بازنشر قانون؛ وضعیت اعتبار ماده باید با منبع رسمی تطبیق شود."
        )
        documents.append({
            "document_id": f"{source['law_id']}:article:{number}",
            "law_id": source["law_id"],
            "title_fa": source["title"],
            "article_number": number,
            "body_fa": raw,
            "status_fa": status,
            "source_url": source.get("resolved_url", source["url"]),
            "official_source_url": source["official"],
            "enactment_date": source["enactment"],
            "source_retrieved_at": retrieved,
            "source_domain": urlparse(source["url"]).netloc,
            "document_type": "statute_article",
            "verification": "mirror_text_pending_official_article_by_article_validation",
        })
    # Repeated article numbers are retained only once, preferring the longest text.
    unique = {}
    for item in documents:
        key = item["article_number"]
        if key not in unique or len(item["body_fa"]) > len(unique[key]["body_fa"]):
            unique[key] = item
    return list(unique.values())


def fetch_source(source: dict, session: requests.Session) -> tuple[str, str]:
    errors = []
    for url in [source["url"], *source.get("fallbacks", [])]:
        try:
            response = session.get(url, timeout=45, headers={"User-Agent": USER_AGENT})
            response.raise_for_status()
            response.encoding = response.apparent_encoding or "utf-8"
            text = extract_main_text(response.text)
            source["resolved_url"] = url
            articles = split_articles(text, source, datetime.now(timezone.utc).isoformat())
            if len(articles) >= source["min_articles"]:
                return text, url
            errors.append(f"{url}: only {len(articles)} articles parsed")
        except Exception as exc:
            errors.append(f"{url}: {exc}")
    raise RuntimeError(f"Unable to import complete {source['law_id']}: " + " | ".join(errors))


def main() -> None:
    data = json.loads(TARGET.read_text(encoding="utf-8"))
    session = requests.Session()
    retrieved = datetime.now(timezone.utc).isoformat()
    documents = []
    report = []

    for source in SOURCES:
        html_text, resolved = fetch_source(source, session)
        items = split_articles(html_text, source, retrieved)
        if len(items) < source["min_articles"]:
            raise RuntimeError(f"{source['law_id']} incomplete: {len(items)} articles")
        documents.extend(items)
        report.append({
            "law_id": source["law_id"],
            "title_fa": source["title"],
            "article_count": len(items),
            "resolved_url": resolved,
            "official_reference": source["official"],
            "retrieved_at": retrieved,
            "verification": "mirror_imported_official_validation_pending",
        })
        print(f"Imported {source['law_id']}: {len(items)} article records from {resolved}")

    data["documents"] = documents
    counts = {}
    for item in documents:
        counts[item["law_id"]] = counts.get(item["law_id"], 0) + 1
    for law in data.get("priority_laws", []):
        law_id = law.get("id")
        if law_id in counts:
            law["content_status"] = "full_text_imported_offline_official_validation_pending"
            law["article_count"] = counts[law_id]
            law["last_corpus_import_at"] = retrieved
    data["notice_fa"] = (
        "متن مواد قوانین اولویت‌دار برای جست‌وجوی آفلاین در بسته برنامه وارد می‌شود. "
        "منبع هر ماده و وضعیت نیازمند تطبیق رسمی در نتیجه جست‌وجو نمایش داده می‌شود."
    )
    data["corpus_build"] = {
        "built_at": retrieved,
        "article_count": len(documents),
        "laws": report,
        "notice_fa": (
            "متن مواد برای جست‌وجوی آفلاین از بازنشرهای عمومی گردآوری شده است. "
            "این مجموعه جایگزین روزنامه رسمی یا پایگاه ملی قوانین نیست. "
            "وضعیت اعتبار، نسخ و اصلاح هر ماده باید پیش از استناد با منبع رسمی کنترل شود."
        ),
    }
    data["maintenance"]["content_validation_status"] = "mirror_text_imported_official_validation_pending"
    data["maintenance"]["last_corpus_build"] = retrieved
    TARGET.write_text(json.dumps(data, ensure_ascii=False, indent=2) + "\n", encoding="utf-8")
    print(f"Offline legal corpus ready: {len(documents)} articles")
    print(json.dumps(report, ensure_ascii=False, indent=2))


if __name__ == "__main__":
    main()
