import asyncio,os
async def pipe(a,b):
 try:
  while True:
   data=await a.read(65536)
   if not data:break
   b.write(data);await b.drain()
 finally:b.close()
async def bridge(reader,writer):
 a,b=await asyncio.open_connection('127.0.0.1',7881)
 await asyncio.gather(pipe(reader,b),pipe(a,writer),return_exceptions=True)
async def main():
 srv=await asyncio.start_unix_server(bridge,'ice.sock')
 async with srv:await srv.serve_forever()
asyncio.run(main())
