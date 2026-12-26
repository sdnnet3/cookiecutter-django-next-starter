FROM python:3.13-slim-bookworm
ENV PYTHONUNBUFFERED=1 PYTHONDONTWRITEBYTECODE=1
WORKDIR /app
COPY requirements.txt .
RUN pip install --no-cache-dir -r requirements.txt && mkdir /data && chown 1000:1000 /data
USER 1000:1000
COPY . .
CMD ["python", "manage.py", "runserver", "0.0.0.0:8000"]
