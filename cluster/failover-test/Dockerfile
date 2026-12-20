FROM python:3.12-slim
RUN pip install --no-cache-dir mysql-connector-python==9.*
COPY inserter.py /inserter.py
CMD ["python", "-u", "/inserter.py"]
