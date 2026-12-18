using Xunit;

namespace ScAccessControl.Core.Tests;

public sealed class AssemblyMarkerTests
{
    [Fact]
    public void Shared_library_is_available()
    {
        Assert.NotNull(typeof(AssemblyMarker));
    }
}
