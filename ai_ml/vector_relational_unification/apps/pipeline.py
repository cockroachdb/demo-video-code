from typing import List
from datetime import datetime
import json
import logging
from pydantic import BaseModel
import chromadb
from kafka import KafkaConsumer
import threading

# Set up logging
logging.basicConfig(level=logging.INFO)
logger = logging.getLogger(__name__)

# Pydantic models for request validation
class Location(BaseModel):
    coordinates: List[float]
    type: str = "Point"  # Default to "Point" if not provided

class CustomerData(BaseModel):
    date_of_birth: str
    email: str
    gender: str
    id: str
    location: Location

class CustomerMessage(BaseModel):
    after: CustomerData
    key: List[str] = []  # Make key optional with default empty list

# Initialize ChromaDB client
# Using persistent storage - change path as needed
chroma_client = chromadb.HttpClient(host='localhost', port=8000)

# Create or get collection
collection = chroma_client.get_or_create_collection(
    name="customers",
    metadata={"description": "Customer vectors"}
)

def create_customer_vector(customer: CustomerData) -> List[float]:
    # Extract gender and create one-hot encoding.
    gender_lower = customer.gender.lower()
    if gender_lower in ["male", "trans-male"]:
        gender_vector = [0.0, 0.0, 1.0]
    elif gender_lower in ["female", "trans-female"]:
        gender_vector = [0.0, 1.0, 0.0]
    elif gender_lower in ["non-binary"]:
        gender_vector = [1.0, 0.0, 0.0]
    else:
        gender_vector = [0.0, 0.0, 0.0]  # Default for unknown gender
    
    # Extract age and normalize.
    try:
        dob = datetime.strptime(customer.date_of_birth, "%Y-%m-%d")
        age = (datetime.now() - dob).days / 365.25
        normalized_age = (age - 18) / (100 - 18)
    except:
        normalized_age = 0.0
    
    # Extract coordinates, clamp, and normalize.
    lat = customer.location.coordinates[1] if len(customer.location.coordinates) > 1 else 0.0
    lon = customer.location.coordinates[0] if len(customer.location.coordinates) > 0 else 0.0
    
    lat = max(-90, min(90, lat))
    lon = max(-180, min(180, lon))
    
    normalized_lat = (lat + 90) / 180
    normalized_lon = (lon + 180) / 360
    
    return gender_vector + [normalized_age, normalized_lat, normalized_lon]

def create_metadata(customer: CustomerData) -> dict:
    """Create metadata dictionary for ChromaDB storage."""
    return {
        "email": customer.email,
        "gender": customer.gender,
        "date_of_birth": customer.date_of_birth,
        "location_type": customer.location.type,
        "latitude": customer.location.coordinates[1] if len(customer.location.coordinates) > 1 else None,
        "longitude": customer.location.coordinates[0] if len(customer.location.coordinates) > 0 else None,
    }

def process_customer_message(message_data: dict):
    """Process customer message and insert into ChromaDB."""
    try:
        # Parse the message into our Pydantic model
        customer_msg = CustomerMessage(**message_data)
        customer = customer_msg.after
        
        # Create vector from customer data
        vector = create_customer_vector(customer)
        
        # Create metadata
        metadata = create_metadata(customer)
        
        # Create a unique document ID
        doc_id = f"customer_{customer.id}"
        
        # Create a text representation for the document
        document = f"Customer {customer.id}: {customer.email}, {customer.gender}, born {customer.date_of_birth}"
        
        # Insert into ChromaDB
        collection.upsert(
            ids=[doc_id],
            embeddings=[vector],
            documents=[document],
            metadatas=[metadata]
        )
        
        logger.info(f"Successfully processed customer {customer.id}")
        return True
        
    except Exception as e:
        logger.error(f"Error processing customer message: {str(e)}")
        return False

def kafka_consumer_loop():
    """Main Kafka consumer loop."""
    # Configure Kafka consumer
    consumer = KafkaConsumer(
        'customer',  # Topic name - change as needed
        bootstrap_servers=['127.0.0.1:9092'],  # Kafka broker address
        auto_offset_reset='latest',  # Start reading from latest messages
        enable_auto_commit=True,
        group_id='customer-processor-group',  # Consumer group ID
        value_deserializer=lambda x: json.loads(x.decode('utf-8'))
    )
    
    logger.info("Starting Kafka consumer...")
    
    try:
        for message in consumer:
            logger.info(f"Received message: {message.value}")
            
            # Process the customer message
            success = process_customer_message(message.value)
            
            if success:
                logger.info(f"Successfully processed message from offset {message.offset}")
            else:
                logger.error(f"Failed to process message from offset {message.offset}")
                
    except Exception as e:
        logger.error(f"Error in Kafka consumer: {str(e)}")
    finally:
        consumer.close()
        logger.info("Kafka consumer closed")

def start_kafka_consumer():
    kafka_thread = threading.Thread(target=kafka_consumer_loop)
    
    logger.info("Kafka consumer started")
    kafka_thread.start()

if __name__ == "__main__":
    start_kafka_consumer()