#!/usr/bin/env python3
"""
Generate realistic government benefits application data for ODOSS platform testing.
Creates CSV files with application records for multiple benefit programs.
"""

import csv
import random
import datetime
from dataclasses import dataclass, asdict
from typing import List, Dict, Any
import logging
from pathlib import Path

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# Benefits programs with eligibility thresholds
BENEFIT_PROGRAMS = {
    'SNAP': {
        'name': 'Supplemental Nutrition Assistance Program',
        'income_multiplier': 1.30,  # 130% of federal poverty level
        'base_poverty_level': 14580,  # 2023 federal poverty level for 1 person
        'per_person_addition': 5140
    },
    'Medicaid': {
        'name': 'Medicaid',
        'income_multiplier': 1.38,  # 138% of federal poverty level
        'base_poverty_level': 14580,
        'per_person_addition': 5140
    },
    'Housing': {
        'name': 'Housing Assistance',
        'income_multiplier': 0.50,  # 50% of area median income
        'base_median_income': 75000,  # Approximate US median
        'per_person_addition': 10000
    },
    'TANF': {
        'name': 'Temporary Assistance for Needy Families',
        'income_multiplier': 0.75,  # 75% of federal poverty level
        'base_poverty_level': 14580,
        'per_person_addition': 5140,
        'requires_children': True
    },
    'WIC': {
        'name': 'Women, Infants, and Children',
        'income_multiplier': 1.85,  # 185% of federal poverty level
        'base_poverty_level': 14580,
        'per_person_addition': 5140,
        'requires_women_or_children': True
    },
    'Energy': {
        'name': 'Low Income Home Energy Assistance',
        'income_multiplier': 1.50,  # 150% of federal poverty level
        'base_poverty_level': 14580,
        'per_person_addition': 5140
    }
}

# Geographic data with state-specific cost of living multipliers
STATES = {
    'CA': {'name': 'California', 'col_multiplier': 1.25, 'counties': ['Los Angeles', 'San Diego', 'Orange', 'Riverside', 'San Bernardino']},
    'TX': {'name': 'Texas', 'col_multiplier': 0.95, 'counties': ['Harris', 'Dallas', 'Bexar', 'Tarrant', 'Travis']},
    'FL': {'name': 'Florida', 'col_multiplier': 1.0, 'counties': ['Miami-Dade', 'Broward', 'Palm Beach', 'Hillsborough', 'Orange']},
    'NY': {'name': 'New York', 'col_multiplier': 1.30, 'counties': ['New York', 'Kings', 'Queens', 'Nassau', 'Suffolk']},
    'PA': {'name': 'Pennsylvania', 'col_multiplier': 0.95, 'counties': ['Philadelphia', 'Allegheny', 'Montgomery', 'Bucks', 'Delaware']},
    'IL': {'name': 'Illinois', 'col_multiplier': 1.05, 'counties': ['Cook', 'DuPage', 'Lake', 'Will', 'Kane']},
    'OH': {'name': 'Ohio', 'col_multiplier': 0.90, 'counties': ['Cuyahoga', 'Franklin', 'Hamilton', 'Summit', 'Montgomery']},
    'GA': {'name': 'Georgia', 'col_multiplier': 0.95, 'counties': ['Fulton', 'Gwinnett', 'Cobb', 'DeKalb', 'Clayton']},
    'NC': {'name': 'North Carolina', 'col_multiplier': 0.95, 'counties': ['Mecklenburg', 'Wake', 'Guilford', 'Forsyth', 'Durham']},
    'MI': {'name': 'Michigan', 'col_multiplier': 0.90, 'counties': ['Wayne', 'Oakland', 'Macomb', 'Kent', 'Genesee']}
}

# Age distributions
AGE_RANGES = [(18, 25), (26, 35), (36, 45), (46, 55), (56, 65), (66, 75)]

# Employment status options
EMPLOYMENT_STATUS = [
    'employed_full_time', 
    'employed_part_time', 
    'unemployed', 
    'retired', 
    'disabled', 
    'student'
]

@dataclass
class BenefitApplication:
    """Represents a single benefit application"""
    application_id: str
    applicant_id: str
    application_date: str
    state: str
    county: str
    zip_code: str
    age: int
    gender: str
    family_size: int
    has_children: bool
    children_under_5: int
    annual_income: float
    employment_status: str
    has_disability: bool
    is_veteran: bool
    program: str
    eligibility_status: str
    denial_reason: str
    processing_days: int
    benefit_amount: float
    
def generate_application_id(index: int, date: datetime.datetime) -> str:
    """Generate unique application ID"""
    return f"APP-{date.strftime('%Y%m')}-{index:06d}"

def generate_applicant_id(index: int) -> str:
    """Generate unique applicant ID"""
    return f"APL-{index:08d}"

def calculate_eligibility(applicant: Dict[str, Any], program: str) -> tuple[bool, str, float]:
    """Calculate eligibility for a specific program"""
    program_config = BENEFIT_PROGRAMS[program]
    state_col = STATES[applicant['state']]['col_multiplier']
    
    # Calculate income threshold based on family size
    if 'base_median_income' in program_config:
        base_threshold = program_config['base_median_income']
    else:
        base_threshold = program_config['base_poverty_level']
    
    threshold = (base_threshold + 
                (applicant['family_size'] - 1) * program_config['per_person_addition']) * \
                program_config['income_multiplier'] * state_col
    
    # Check basic income eligibility
    if applicant['annual_income'] > threshold:
        return False, 'income_exceeds_limit', 0.0
    
    # Check program-specific requirements
    if program == 'TANF' and not applicant['has_children']:
        return False, 'no_dependent_children', 0.0
    
    if program == 'WIC':
        if applicant['gender'] == 'F' and (applicant['age'] < 45 or applicant['children_under_5'] > 0):
            pass  # Eligible
        else:
            return False, 'not_wic_eligible_demographic', 0.0
    
    # Calculate benefit amount (simplified)
    benefit_amount = max(50, min(800, (threshold - applicant['annual_income']) / 12))
    
    # Add some random denial for realism (5% random denial rate)
    if random.random() < 0.05:
        return False, 'verification_failed', 0.0
    
    return True, 'approved', benefit_amount

def generate_applications(num_applications: int) -> List[BenefitApplication]:
    """Generate specified number of benefit applications"""
    applications = []
    start_date = datetime.datetime.now() - datetime.timedelta(days=365)
    
    for i in range(num_applications):
        # Generate application date (random within last year)
        app_date = start_date + datetime.timedelta(days=random.randint(0, 365))
        
        # Select random state and county
        state = random.choice(list(STATES.keys()))
        county = random.choice(STATES[state]['counties'])
        
        # Generate applicant demographics
        age = random.randint(*random.choice(AGE_RANGES))
        gender = random.choice(['M', 'F'])
        family_size = random.choices([1, 2, 3, 4, 5, 6], weights=[25, 30, 20, 15, 7, 3])[0]
        has_children = family_size > 1 and random.random() < 0.7
        children_under_5 = random.randint(0, min(2, family_size - 1)) if has_children else 0
        
        # Generate income based on employment status
        employment = random.choice(EMPLOYMENT_STATUS)
        if employment == 'employed_full_time':
            annual_income = random.gauss(45000, 20000)
        elif employment == 'employed_part_time':
            annual_income = random.gauss(20000, 10000)
        elif employment == 'unemployed':
            annual_income = random.gauss(5000, 3000)
        elif employment == 'retired':
            annual_income = random.gauss(25000, 15000)
        elif employment == 'disabled':
            annual_income = random.gauss(12000, 5000)
        else:  # student
            annual_income = random.gauss(8000, 5000)
        
        annual_income = max(0, annual_income)
        
        # Other attributes
        has_disability = employment == 'disabled' or random.random() < 0.15
        is_veteran = random.random() < 0.08
        
        # Generate application for random program
        program = random.choice(list(BENEFIT_PROGRAMS.keys()))
        
        # Calculate eligibility
        applicant_data = {
            'state': state,
            'family_size': family_size,
            'annual_income': annual_income,
            'has_children': has_children,
            'children_under_5': children_under_5,
            'gender': gender,
            'age': age
        }
        
        is_eligible, reason, benefit_amount = calculate_eligibility(applicant_data, program)
        
        # Create application
        application = BenefitApplication(
            application_id=generate_application_id(i, app_date),
            applicant_id=generate_applicant_id(i),
            application_date=app_date.strftime('%Y-%m-%d'),
            state=state,
            county=county,
            zip_code=f"{random.randint(10000, 99999)}",
            age=age,
            gender=gender,
            family_size=family_size,
            has_children=has_children,
            children_under_5=children_under_5,
            annual_income=round(annual_income, 2),
            employment_status=employment,
            has_disability=has_disability,
            is_veteran=is_veteran,
            program=program,
            eligibility_status='approved' if is_eligible else 'denied',
            denial_reason='' if is_eligible else reason,
            processing_days=random.randint(3, 45),
            benefit_amount=round(benefit_amount, 2) if is_eligible else 0.0
        )
        
        applications.append(application)
    
    return applications

def save_to_csv(applications: List[BenefitApplication], filename: str):
    """Save applications to CSV file"""
    if not applications:
        logger.warning("No applications to save")
        return
    
    # Ensure output directory exists
    output_dir = Path(filename).parent
    output_dir.mkdir(parents=True, exist_ok=True)
    
    # Write CSV
    with open(filename, 'w', newline='') as csvfile:
        fieldnames = list(asdict(applications[0]).keys())
        writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
        writer.writeheader()
        
        for app in applications:
            writer.writerow(asdict(app))
    
    logger.info(f"Saved {len(applications)} applications to {filename}")

def generate_monthly_batches(total_applications: int, output_dir: str):
    """Generate applications in monthly batches for time series analysis"""
    output_path = Path(output_dir)
    output_path.mkdir(parents=True, exist_ok=True)
    
    applications_per_month = total_applications // 12
    remainder = total_applications % 12
    
    all_applications = []
    
    for month in range(12):
        # Calculate number of applications for this month
        num_apps = applications_per_month + (1 if month < remainder else 0)
        
        # Generate applications
        month_applications = generate_applications(num_apps)
        all_applications.extend(month_applications)
        
        # Save monthly file
        month_date = datetime.datetime.now() - datetime.timedelta(days=30 * (12 - month))
        month_filename = output_path / f"applications_{month_date.strftime('%Y%m')}.csv"
        save_to_csv(month_applications, str(month_filename))
    
    # Save complete dataset
    save_to_csv(all_applications, str(output_path / "applications_complete.csv"))
    
    return all_applications

def main():
    """Main execution function"""
    logger.info("Starting benefits data generation")
    
    # Set random seed for reproducibility
    random.seed(42)
    
    # Generate data
    output_dir = "/Users/soaham/Code/aws/odoss-git-root/data/generated/benefits"
    applications = generate_monthly_batches(1500, output_dir)
    
    # Print summary statistics
    logger.info("\nGeneration Summary:")
    logger.info(f"Total applications generated: {len(applications)}")
    
    # Program distribution
    program_counts = {}
    for app in applications:
        program_counts[app.program] = program_counts.get(app.program, 0) + 1
    
    logger.info("\nApplications by program:")
    for program, count in sorted(program_counts.items()):
        logger.info(f"  {program}: {count}")
    
    # Approval rate
    approved = sum(1 for app in applications if app.eligibility_status == 'approved')
    logger.info(f"\nOverall approval rate: {approved/len(applications)*100:.1f}%")
    
    # State distribution
    state_counts = {}
    for app in applications:
        state_counts[app.state] = state_counts.get(app.state, 0) + 1
    
    logger.info("\nApplications by state:")
    for state, count in sorted(state_counts.items()):
        logger.info(f"  {state}: {count}")

if __name__ == "__main__":
    main()