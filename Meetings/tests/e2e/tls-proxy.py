"""Loopback-only TLS relay for isolated media acceptance. Never deploy this test CA."""
import asyncio, ssl, sys
async def handle(reader, writer):
    upstream_reader, upstream_writer = await asyncio.open_connection('127.0.0.1', 18497)
    async def pipe(source, destination):
        try:
            while data := await source.read(65536):
                destination.write(data)
                await destination.drain()
        except (ConnectionError, asyncio.CancelledError):
            pass
        finally:
            destination.close()
    await asyncio.gather(pipe(reader, upstream_writer), pipe(upstream_reader, writer))
async def main():
    context=ssl.SSLContext(ssl.PROTOCOL_TLS_SERVER)
    context.minimum_version=ssl.TLSVersion.TLSv1_2
    context.load_cert_chain(sys.argv[1],sys.argv[2])
    server=await asyncio.start_server(handle,'127.0.0.1',18496,ssl=context)
    async with server: await server.serve_forever()
asyncio.run(main())
