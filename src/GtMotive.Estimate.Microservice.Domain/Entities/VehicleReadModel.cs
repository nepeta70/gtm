using System;

namespace GtMotive.Estimate.Microservice.Domain.Entities
{
    /// <summary>
    /// Flat read model for listing available vehicles. No behavior, only data.
    /// </summary>
    /// <param name="Id">Unique identifier of the vehicle.</param>
    /// <param name="Brand">Vehicle manufacturer or brand name.</param>
    /// <param name="Model">Vehicle model name.</param>
    /// <param name="LicensePlate">Vehicle registration or license plate identifier.</param>
    /// <param name="ManufactureDate">Date the vehicle was manufactured.</param>
    public sealed record VehicleReadModel(
        Guid Id,
        string Brand,
        string Model,
        string LicensePlate,
        DateTime ManufactureDate);
}
