FROM python:3.12-slim
RUN pip install --no-cache-dir faker==37.* mysql-connector-python==9.* bcrypt==4.*
COPY seed.py /seed.py
CMD ["python", "-u", "/seed.py"]
