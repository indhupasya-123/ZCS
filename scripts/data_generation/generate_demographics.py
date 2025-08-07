#!/usr/bin/env python3
"""
Generate county-level demographic data for geographic analysis.
Creates CSV files with population statistics for each county.
"""

import csv
import random
import logging
from pathlib import Path
from dataclasses import dataclass, asdict
from typing import List

# Configure logging
logging.basicConfig(level=logging.INFO, format='%(asctime)s - %(levelname)s - %(message)s')
logger = logging.getLogger(__name__)

# County demographic data with realistic population distributions
COUNTY_DEMOGRAPHICS = {
    'CA': {
        'Los Angeles': {'population': 10014009, 'urban_pct': 0.95, 'median_income': 65000},
        'San Diego': {'population': 3338330, 'urban_pct': 0.92, 'median_income': 75000},
        'Orange': {'population': 3175692, 'urban_pct': 0.94, 'median_income': 85000},
        'Riverside': {'population': 2470546, 'urban_pct': 0.75, 'median_income': 60000},
        'San Bernardino': {'population': 2180085, 'urban_pct': 0.70, 'median_income': 55000}
    },
    'TX': {
        'Harris': {'population': 4713325, 'urban_pct': 0.88, 'median_income': 60000},
        'Dallas': {'population': 2635516, 'urban_pct': 0.85, 'median_income': 58000},
        'Bexar': {'population': 2003554, 'urban_pct': 0.82, 'median_income': 52000},
        'Tarrant': {'population': 2102515, 'urban_pct': 0.80, 'median_income': 62000},
        'Travis': {'population': 1273954, 'urban_pct': 0.85, 'median_income': 70000}
    },
    'FL': {
        'Miami-Dade': {'population': 2716940, 'urban_pct': 0.95, 'median_income': 51000},
        'Broward': {'population': 1952778, 'urban_pct': 0.93, 'median_income': 56000},
        'Palm Beach': {'population': 1496770, 'urban_pct': 0.85, 'median_income': 60000},
        'Hillsborough': {'population': 1471968, 'urban_pct': 0.82, 'median_income': 55000},
        'Orange': {'population': 1393452, 'urban_pct': 0.88, 'median_income': 52000}
    },
    'NY': {
        'New York': {'population': 1628706, 'urban_pct': 1.0, 'median_income': 62000},
        'Kings': {'population': 2648771, 'urban_pct': 1.0, 'median_income': 56000},
        'Queens': {'population': 2358582, 'urban_pct': 1.0, 'median_income': 65000},
        'Nassau': {'population': 1369514, 'urban_pct': 0.95, 'median_income': 105000},
        'Suffolk': {'population': 1476601, 'urban_pct': 0.80, 'median_income': 95000}
    },
    'PA': {
        'Philadelphia': {'population': 1584064, 'urban_pct': 1.0, 'median_income': 45000},
        'Allegheny': {'population': 1225578, 'urban_pct': 0.85, 'median_income': 55000},
        'Montgomery': {'population': 830915, 'urban_pct': 0.82, 'median_income': 85000},
        'Bucks': {'population': 628341, 'urban_pct': 0.75, 'median_income': 80000},
        'Delaware': {'population': 566897, 'urban_pct': 0.88, 'median_income': 70000}
    },
    'IL': {
        'Cook': {'population': 5275541, 'urban_pct': 0.92, 'median_income': 60000},
        'DuPage': {'population': 932708, 'urban_pct': 0.85, 'median_income': 85000},
        'Lake': {'population': 703910, 'urban_pct': 0.80, 'median_income': 80000},
        'Will': {'population': 690743, 'urban_pct': 0.75, 'median_income': 75000},
        'Kane': {'population': 534216, 'urban_pct': 0.78, 'median_income': 70000}
    },
    'OH': {
        'Cuyahoga': {'population': 1249352, 'urban_pct': 0.88, 'median_income': 48000},
        'Franklin': {'population': 1316756, 'urban_pct': 0.85, 'median_income': 55000},
        'Hamilton': {'population': 817473, 'urban_pct': 0.82, 'median_income': 52000},
        'Summit': {'population': 541968, 'urban_pct': 0.80, 'median_income': 50000},
        'Montgomery': {'population': 535153, 'urban_pct': 0.78, 'median_income': 45000}
    },
    'GA': {
        'Fulton': {'population': 1063937, 'urban_pct': 0.90, 'median_income': 65000},
        'Gwinnett': {'population': 936250, 'urban_pct': 0.82, 'median_income': 62000},
        'Cobb': {'population': 760141, 'urban_pct': 0.85, 'median_income': 70000},
        'DeKalb': {'population': 764382, 'urban_pct': 0.88, 'median_income': 58000},
        'Clayton': {'population': 292256, 'urban_pct': 0.80, 'median_income': 45000}
    },
    'NC': {
        'Mecklenburg': {'population': 1110356, 'urban_pct': 0.88, 'median_income': 62000},
        'Wake': {'population': 1111761, 'urban_pct': 0.82, 'median_income': 72000},
        'Guilford': {'population': 537174, 'urban_pct': 0.78, 'median_income': 48000},
        'Forsyth': {'population': 382295, 'urban_pct': 0.75, 'median_income': 50000},
        'Durham': {'population': 321488, 'urban_pct': 0.85, 'median_income': 58000}
    },
    'MI': {
        'Wayne': {'population': 1749343, 'urban_pct': 0.88, 'median_income': 45000},
        'Oakland': {'population': 1274395, 'urban_pct': 0.85, 'median_income': 72000},
        'Macomb': {'population': 873972, 'urban_pct': 0.82, 'median_income': 58000},
        'Kent': {'population': 656955, 'urban_pct': 0.75, 'median_income': 55000},
        'Genesee': {'population': 405813, 'urban_pct': 0.70, 'median_income': 42000}
    }
}

@dataclass
class CountyDemographics:
    """Represents demographic data for a county"""
    state: str
    county: str
    population: int
    urban_percentage: float
    rural_percentage: float
    median_household_income: float
    poverty_rate: float
    unemployment_rate: float
    percent_under_18: float
    percent_over_65: float
    percent_disabled: float
    percent_veterans: float
    percent_no_health_insurance: float
    median_age: float
    households_receiving_snap: float
    households_receiving_medicaid: float
    average_household_size: float
    
def calculate_derived_demographics(base_data: dict, state: str, county: str) -> CountyDemographics:
    """Calculate realistic demographic distributions based on base data"""
    
    # Base values from our data
    population = base_data['population']
    urban_pct = base_data['urban_pct']
    median_income = base_data['median_income']
    
    # Calculate poverty rate (inverse correlation with median income)
    # National median ~$65k, national poverty ~12%
    income_ratio = median_income / 65000
    poverty_rate = max(5, min(30, 12 / income_ratio + random.gauss(0, 2)))
    
    # Unemployment (correlates with poverty)
    unemployment_rate = max(2, min(15, poverty_rate * 0.5 + random.gauss(0, 1)))
    
    # Age distributions (urban areas tend to be younger)
    percent_under_18 = 22 + (1 - urban_pct) * 3 + random.gauss(0, 2)
    percent_over_65 = 16 + (1 - urban_pct) * 4 + random.gauss(0, 2)
    median_age = 38 + (1 - urban_pct) * 3 + random.gauss(0, 2)
    
    # Other demographics
    percent_disabled = 12 + poverty_rate * 0.3 + random.gauss(0, 1)
    percent_veterans = 7 + (1 - urban_pct) * 2 + random.gauss(0, 1)
    percent_no_health_insurance = max(5, min(25, poverty_rate * 0.8 + random.gauss(0, 2)))
    
    # Program participation (correlates with poverty)
    households_receiving_snap = max(5, min(40, poverty_rate * 1.2 + random.gauss(0, 3)))
    households_receiving_medicaid = max(10, min(50, poverty_rate * 1.5 + random.gauss(0, 3)))
    
    # Household size (slightly larger in rural areas)
    average_household_size = 2.5 + (1 - urban_pct) * 0.3 + random.gauss(0, 0.1)
    
    return CountyDemographics(
        state=state,
        county=county,
        population=population,
        urban_percentage=round(urban_pct * 100, 1),
        rural_percentage=round((1 - urban_pct) * 100, 1),
        median_household_income=median_income,
        poverty_rate=round(poverty_rate, 1),
        unemployment_rate=round(unemployment_rate, 1),
        percent_under_18=round(percent_under_18, 1),
        percent_over_65=round(percent_over_65, 1),
        percent_disabled=round(percent_disabled, 1),
        percent_veterans=round(percent_veterans, 1),
        percent_no_health_insurance=round(percent_no_health_insurance, 1),
        median_age=round(median_age, 1),
        households_receiving_snap=round(households_receiving_snap, 1),
        households_receiving_medicaid=round(households_receiving_medicaid, 1),
        average_household_size=round(average_household_size, 2)
    )

def generate_all_demographics() -> List[CountyDemographics]:
    """Generate demographics for all counties"""
    demographics = []
    
    for state, counties in COUNTY_DEMOGRAPHICS.items():
        for county, base_data in counties.items():
            county_demo = calculate_derived_demographics(base_data, state, county)
            demographics.append(county_demo)
    
    return demographics

def save_demographics_to_csv(demographics: List[CountyDemographics], filename: str):
    """Save demographics to CSV file"""
    if not demographics:
        logger.warning("No demographics to save")
        return
    
    # Ensure output directory exists
    output_dir = Path(filename).parent
    output_dir.mkdir(parents=True, exist_ok=True)
    
    # Write CSV
    with open(filename, 'w', newline='') as csvfile:
        fieldnames = list(asdict(demographics[0]).keys())
        writer = csv.DictWriter(csvfile, fieldnames=fieldnames)
        writer.writeheader()
        
        for demo in demographics:
            writer.writerow(asdict(demo))
    
    logger.info(f"Saved demographics for {len(demographics)} counties to {filename}")

def generate_demographic_summary(demographics: List[CountyDemographics]) -> dict:
    """Generate summary statistics for demographics"""
    summary = {
        'total_counties': len(demographics),
        'total_population': sum(d.population for d in demographics),
        'avg_poverty_rate': sum(d.poverty_rate for d in demographics) / len(demographics),
        'avg_unemployment_rate': sum(d.unemployment_rate for d in demographics) / len(demographics),
        'avg_snap_participation': sum(d.households_receiving_snap for d in demographics) / len(demographics),
        'avg_medicaid_participation': sum(d.households_receiving_medicaid for d in demographics) / len(demographics)
    }
    
    return summary

def main():
    """Main execution function"""
    logger.info("Starting demographic data generation")
    
    # Set random seed for reproducibility
    random.seed(42)
    
    # Generate demographics
    demographics = generate_all_demographics()
    
    # Save to CSV
    output_file = "/Users/soaham/Code/aws/odoss-git-root/data/generated/demographics/county_demographics.csv"
    save_demographics_to_csv(demographics, output_file)
    
    # Generate and print summary
    summary = generate_demographic_summary(demographics)
    
    logger.info("\nDemographic Generation Summary:")
    logger.info(f"Total counties: {summary['total_counties']}")
    logger.info(f"Total population: {summary['total_population']:,}")
    logger.info(f"Average poverty rate: {summary['avg_poverty_rate']:.1f}%")
    logger.info(f"Average unemployment rate: {summary['avg_unemployment_rate']:.1f}%")
    logger.info(f"Average SNAP participation: {summary['avg_snap_participation']:.1f}%")
    logger.info(f"Average Medicaid participation: {summary['avg_medicaid_participation']:.1f}%")
    
    # State-level summary
    logger.info("\nCounties by state:")
    state_counts = {}
    for demo in demographics:
        state_counts[demo.state] = state_counts.get(demo.state, 0) + 1
    
    for state, count in sorted(state_counts.items()):
        logger.info(f"  {state}: {count} counties")

if __name__ == "__main__":
    main()