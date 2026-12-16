// Regression tests for bugs found while reviewing the project.

import request from 'supertest';

import {
  createTestContext,
  type TestContext,
  type TestUser,
} from './helpers/test-app.js';

describe('Regressions (e2e)', () => {
  let ctx: TestContext;
  let admin: TestUser;
  let technician: TestUser;
  let customer: TestUser;

  beforeAll(async () => {
    ctx = await createTestContext();
    admin = await ctx.createUser('ADMIN');
    technician = await ctx.createUser('TECHNICIAN');
    customer = await ctx.createUser('CUSTOMER');
  });

  afterAll(async () => {
    await ctx.close();
  });

  const http = () => request(ctx.app.getHttpServer());

  // drizzle-orm wraps pg errors in DrizzleQueryError, so the old
  // `error.code === '23505'` check never matched and every
  // duplicate produced a 500 instead of a 409.

  it('duplicate station code -> 409 (create)', async () => {
    const stationCode = `DUP-${Date.now()}`;

    await http()
      .post('/stations')
      .set(admin.auth)
      .send({ stationCode, name: 'A' })
      .expect(201);

    await http()
      .post('/stations')
      .set(admin.auth)
      .send({ stationCode, name: 'B' })
      .expect(409);
  });

  it('duplicate station code -> 409 (update)', async () => {
    const a = `UPA-${Date.now()}`;
    const b = `UPB-${Date.now()}`;

    await http()
      .post('/stations')
      .set(admin.auth)
      .send({ stationCode: a, name: 'A' })
      .expect(201);
    const second = await http()
      .post('/stations')
      .set(admin.auth)
      .send({ stationCode: b, name: 'B' })
      .expect(201);

    await http()
      .patch(`/stations/${second.body.id}`)
      .set(admin.auth)
      .send({ stationCode: a })
      .expect(409);
  });

  it('duplicate power bank identifier -> 409', async () => {
    const deviceIdentifier = `PB-DUP-${Date.now()}`;

    await http()
      .post('/power-banks')
      .set(admin.auth)
      .send({ deviceIdentifier })
      .expect(201);
    await http()
      .post('/power-banks')
      .set(admin.auth)
      .send({ deviceIdentifier })
      .expect(409);
  });

  it('duplicate registration email -> 409', async () => {
    const body = {
      fullName: 'Dup User',
      email: `dup-${Date.now()}@test.buno`,
      password: 'Password123!',
    };

    await http().post('/auth/register').send(body).expect(201);
    await http().post('/auth/register').send(body).expect(409);
  });

  it('stations GET endpoints stay public while writes require ADMIN', async () => {
    const station = await ctx.createStation('ONLINE');

    await http().get('/stations').expect(200);
    await http().get(`/stations/${station.id}`).expect(200);
    await http().get(`/stations/${station.id}/ports`).expect(200);

    await http()
      .post('/stations')
      .send({ stationCode: `NOAUTH-${Date.now()}`, name: 'X' })
      .expect(401);

    await http()
      .post('/stations')
      .set(customer.auth)
      .send({ stationCode: `CUST-${Date.now()}`, name: 'X' })
      .expect(403);

    await http()
      .post('/stations')
      .set(technician.auth)
      .send({ stationCode: `TECH-${Date.now()}`, name: 'X' })
      .expect(403);

    await http()
      .patch(`/stations/${station.id}`)
      .set(customer.auth)
      .send({ name: 'Hacked' })
      .expect(403);
  });

  it('power-banks and port status mutations enforce auth and roles', async () => {
    const station = await ctx.createStation('ONLINE');
    const portId = station.ports[0].id;

    await http()
      .post('/power-banks')
      .send({ deviceIdentifier: `PB-NOAUTH-${Date.now()}` })
      .expect(401);

    await http()
      .post('/power-banks')
      .set(customer.auth)
      .send({ deviceIdentifier: `PB-CUST-${Date.now()}` })
      .expect(403);

    await http()
      .post('/power-banks')
      .set(technician.auth)
      .send({ deviceIdentifier: `PB-TECH-${Date.now()}` })
      .expect(403);

    await http()
      .patch(`/ports/${portId}/status`)
      .send({ status: 'DISABLED' })
      .expect(401);

    await http()
      .patch(`/ports/${portId}/status`)
      .set(customer.auth)
      .send({ status: 'DISABLED' })
      .expect(403);

    await http()
      .patch(`/ports/${portId}/status`)
      .set(technician.auth)
      .send({ status: 'DISABLED' })
      .expect(200);
  });

  it('cannot manually change port status while under IN_PROGRESS maintenance', async () => {
    const station = await ctx.createStation('ONLINE');
    const portId = station.ports[0].id;

    const created = await http()
      .post('/maintenance')
      .set(admin.auth)
      .send({
        targetType: 'PORT',
        targetId: portId,
        maintenanceType: 'CORRECTIVE',
        title: 'Broken lock',
      })
      .expect(201);

    await http()
      .patch(`/maintenance/${created.body.id}/start`)
      .set(admin.auth)
      .expect(200);

    await http()
      .patch(`/ports/${portId}/status`)
      .set(admin.auth)
      .send({ status: 'EMPTY' })
      .expect(409);
  });
});
