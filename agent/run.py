"""Command-line entry point: python -m agent.run ingest"""
import logging
import sys

from db.database import init_db


def main() -> None:
    logging.basicConfig(level=logging.INFO, format="%(asctime)s %(levelname)s %(message)s")
    job = sys.argv[1] if len(sys.argv) > 1 else "ingest"
    print("Database:", init_db())
    if job == "ingest":
        from agent import ingest
        print("Ingest:", ingest.run())
    else:
        sys.exit(f"Unknown job: {job}. Available: ingest")


if __name__ == "__main__":
    main()
