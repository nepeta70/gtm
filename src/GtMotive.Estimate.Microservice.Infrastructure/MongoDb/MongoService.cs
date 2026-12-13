using System;
using GtMotive.Estimate.Microservice.Infrastructure.Fleet.MongoDb;
using GtMotive.Estimate.Microservice.Infrastructure.MongoDb.Settings;
using Microsoft.Extensions.Logging;
using Microsoft.Extensions.Options;
using MongoDB.Bson.Serialization;
using MongoDB.Driver;

namespace GtMotive.Estimate.Microservice.Infrastructure.MongoDb
{
    public class MongoService
    {
        private static readonly Action<ILogger, string, Exception> InitializationFailed =
    LoggerMessage.Define<string>(
        LogLevel.Error,
        new EventId(1, nameof(InitializationFailed)),
        "Failed to initialize MongoService for database {DatabaseName}.");

        private readonly ILogger<MongoService> _logger;

        public MongoService(IOptions<MongoDbSettings> options, ILogger<MongoService> logger)
        {
            ArgumentNullException.ThrowIfNull(options);
            ArgumentNullException.ThrowIfNull(logger);

            _logger = logger;

            var settings = options.Value;

            if (string.IsNullOrWhiteSpace(settings.ConnectionString))
            {
                throw new InvalidOperationException("MongoDb:ConnectionString is missing or empty.");
            }

            try
            {
                var mongoUrl = MongoUrl.Create(settings.ConnectionString);

                MongoClient = new MongoClient(mongoUrl);

                Database = MongoClient.GetDatabase(settings.MongoDbDatabaseName);

                RegisterBsonClasses();
            }
            catch (Exception ex)
            {
                InitializationFailed(
                    _logger,
                    settings.MongoDbDatabaseName,
                    ex);

                throw new InvalidOperationException(
                    $"Failed to initialize MongoDB for database '{settings.MongoDbDatabaseName}'.",
                    ex);
            }
        }

        public IMongoClient MongoClient { get; }

        public IMongoDatabase Database { get; }

        private static void RegisterBsonClasses()
        {
            if (!BsonClassMap.IsClassMapRegistered(typeof(VehicleDocument)))
            {
                BsonClassMap.RegisterClassMap<VehicleDocument>(map =>
                {
                    map.AutoMap();
                    map.SetIgnoreExtraElements(true);
                });
            }
        }
    }
}
