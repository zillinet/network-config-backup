FROM python:3.13-slim
RUN pip install --no-cache-dir paramiko==5.1.0 aiosmtpd
COPY fake.py /fake.py
CMD ["python", "-u", "/fake.py"]
