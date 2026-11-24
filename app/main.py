from fastapi import FastAPI


app = FastAPI()

@app.get("/health")
def health():
    return {"status": "ok"}


@app.get("/info")
def info():
    return {"project": "aws-devsecops-project", "version": "0.1.0"}



