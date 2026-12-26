# The vote app image of the project. Official multi-arch Python base image (amd64 and arm64).
FROM python:3.12-alpine

WORKDIR /app

COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

COPY . /app

# Each image version shows its own version number and its own pair of options.
# OPTION_A and OPTION_B can still be overridden at run time (for example from a ConfigMap).
ARG APP_VERSION=v1
ARG OPTION_A=Emacs
ARG OPTION_B=Vi
ENV APP_VERSION=${APP_VERSION} \
    OPTION_A=${OPTION_A} \
    OPTION_B=${OPTION_B} \
    PYTHONDONTWRITEBYTECODE=1

# Run as a user that is not root, and listen on a port above 1024, so the container needs no privilege.
# gunicorn keeps its worker files in /dev/shm, so the root filesystem can be read-only.
RUN adduser -D -u 10001 vote
USER 10001

EXPOSE 8080

CMD ["gunicorn", "app:app", "-b", "0.0.0.0:8080", "--worker-tmp-dir", "/dev/shm", "--log-file", "-", "--access-logfile", "-", "--workers", "2"]
