FROM python:3.13-slim-bookworm
RUN pip install --no-cache-dir cookiecutter==2.7.1
ENV HOME=/tmp
ENTRYPOINT ["cookiecutter"]
