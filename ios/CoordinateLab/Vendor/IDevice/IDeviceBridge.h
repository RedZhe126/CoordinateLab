#ifndef IDeviceBridge_h
#define IDeviceBridge_h

#include <stdbool.h>
#include <stdint.h>
#include <sys/socket.h>

typedef struct AdapterHandle AdapterHandle;
typedef struct LocationSimulationHandle LocationSimulationHandle;
typedef struct RemoteServerHandle RemoteServerHandle;
typedef struct RpPairingFileHandle RpPairingFileHandle;
typedef struct RsdHandshakeHandle RsdHandshakeHandle;

typedef struct IdeviceFfiError {
    int32_t code;
    int32_t sub_code;
    const char *message;
} IdeviceFfiError;

IdeviceFfiError *rp_pairing_file_read(
    const char *path,
    RpPairingFileHandle **out_pairing_file
);
void rp_pairing_file_free(RpPairingFileHandle *handle);

IdeviceFfiError *tunnel_create_rppairing(
    const struct sockaddr *address,
    socklen_t address_length,
    const char *hostname,
    RpPairingFileHandle *pairing_file,
    const char *(*pin_callback)(void *context),
    void *pin_context,
    AdapterHandle **out_adapter,
    RsdHandshakeHandle **out_handshake
);

IdeviceFfiError *remote_server_connect_rsd(
    AdapterHandle *adapter,
    RsdHandshakeHandle *handshake,
    RemoteServerHandle **out_server
);

IdeviceFfiError *location_simulation_new(
    RemoteServerHandle *server,
    LocationSimulationHandle **out_location
);
IdeviceFfiError *location_simulation_set(
    LocationSimulationHandle *location,
    double latitude,
    double longitude
);
IdeviceFfiError *location_simulation_clear(LocationSimulationHandle *location);

void location_simulation_free(LocationSimulationHandle *handle);
void remote_server_free(RemoteServerHandle *handle);
void rsd_handshake_free(RsdHandshakeHandle *handle);
void adapter_free(AdapterHandle *handle);
void idevice_error_free(IdeviceFfiError *error);

#endif
