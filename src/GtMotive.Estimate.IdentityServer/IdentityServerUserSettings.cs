using System.Collections.ObjectModel;

namespace GtMotive.Estimate.IdentityServer
{
    /// <summary>
    /// Identifies the user settings for IdentityServer, including subject ID, username, password, and roles.
    /// </summary>
    internal sealed class IdentityServerUserSettings
    {
        public string SubjectId { get; set; } = string.Empty;
        public string Username { get; set; } = string.Empty;
        public string Password { get; set; } = string.Empty;
        public Collection<string> Roles { get; set; } = [];
    }
}
