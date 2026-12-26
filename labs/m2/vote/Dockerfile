# Official multi-arch Python base image (amd64 and arm64)
FROM python:3.12-alpine

# Set the application directory
WORKDIR /app

# Install our requirements.txt
COPY requirements.txt /app/requirements.txt
RUN pip install --no-cache-dir -r requirements.txt

# Copy our code from the current folder to /app inside the container
COPY . /app

# Each image version shows its own version number and its own pair of options.
# OPTION_A and OPTION_B can still be overridden at run time (for example from a ConfigMap).
ARG APP_VERSION=v1
ARG OPTION_A=Emacs
ARG OPTION_B=Vi
ENV APP_VERSION=${APP_VERSION} \
    OPTION_A=${OPTION_A} \
    OPTION_B=${OPTION_B}

# Make port 80 available for links and/or publish
EXPOSE 80

# Define our command to be run when launching the container
CMD ["gunicorn", "app:app", "-b", "0.0.0.0:80", "--log-file", "-", "--access-logfile", "-", "--workers", "4", "--keep-alive", "0"]
