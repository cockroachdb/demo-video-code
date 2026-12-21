from typing import List
from datetime import datetime
import logging
from fastapi import FastAPI, HTTPException
from pydantic import BaseModel
import chromadb
import uvicorn

# Set up logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Pydantic models for request validation
class Location(BaseModel):
    coordinates: List[float]
    type: str = "Point"

class CustomerData(BaseModel):
    date_of_birth: str
    email: str
    gender: str
    id: str
    location: Location

app = FastAPI()

chroma_client = chromadb.HttpClient(host='localhost', port=8000)

# Create or get collection
collection = chroma_client.get_or_create_collection(
    name="customers",
    metadata={"description": "Customer vectors"}
)

@app.get("/search")
async def search_similar_customers(
    customer_id: str,
    n_results: int = 5
):
    """Search for similar customers based on vector similarity."""
    try:
        # Fetch the customer's vector.
        result = collection.get(
            ids=[f"customer_{customer_id}"],
            include=["embeddings"]
        )
        
        if not result["embeddings"].any():
            raise HTTPException(status_code=404, detail="Customer not found")
        
        # Search for similar customers.
        query_vector = result['embeddings'][0]

        search_results = collection.query(
            query_embeddings=[query_vector],
            n_results=n_results,
            include=["distances", "metadatas", "documents"]
        )
        
        return {
            "query_customer_id": customer_id,
            "similar_customers": search_results
        }
        
    except Exception as e:
        raise HTTPException(status_code=500, detail=str(e))

if __name__ == "__main__":
    uvicorn.run(app, host="0.0.0.0", port=3000)