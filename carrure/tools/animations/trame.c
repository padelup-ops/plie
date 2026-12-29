/* Remplit des triangles dans une image, le plus proche devant. z = 1/profondeur (grand = proche).
   cc -O2 -shared -fPIC -o trame.so trame.c */
void trame(int W, int H, int nt, const float *p, const int *tri, int na, const float *attr, float *zb, float *out) {
  for (int t = 0; t < nt; t++) {
    const int i = tri[t * 3], j = tri[t * 3 + 1], k = tri[t * 3 + 2];
    const float ax = p[i * 3], ay = p[i * 3 + 1], bx = p[j * 3], by = p[j * 3 + 1], cx = p[k * 3], cy = p[k * 3 + 1];
    const float area = (bx - ax) * (cy - ay) - (by - ay) * (cx - ax);
    if (area > -1e-6f && area < 1e-6f) continue;
    float x0 = ax < bx ? ax : bx, x1 = ax > bx ? ax : bx, y0 = ay < by ? ay : by, y1 = ay > by ? ay : by;
    if (cx < x0) x0 = cx; if (cx > x1) x1 = cx; if (cy < y0) y0 = cy; if (cy > y1) y1 = cy;
    int X0 = (int)x0, X1 = (int)x1 + 1, Y0 = (int)y0, Y1 = (int)y1 + 1;
    if (x0 < 0) X0 = 0; if (y0 < 0) Y0 = 0; if (X1 > W - 1) X1 = W - 1; if (Y1 > H - 1) Y1 = H - 1;
    for (int y = Y0; y <= Y1; y++) for (int x = X0; x <= X1; x++) {
      const float w0 = ((bx - x) * (cy - y) - (by - y) * (cx - x)) / area, w1 = ((cx - x) * (ay - y) - (cy - y) * (ax - x)) / area, w2 = 1 - w0 - w1;
      if (w0 < -1e-4f || w1 < -1e-4f || w2 < -1e-4f) continue;
      const float z = w0 * p[i * 3 + 2] + w1 * p[j * 3 + 2] + w2 * p[k * 3 + 2];
      const int o = y * W + x;
      if (z <= zb[o]) continue;
      zb[o] = z;
      for (int a = 0; a < na; a++) out[o * na + a] = w0 * attr[i * na + a] + w1 * attr[j * na + a] + w2 * attr[k * na + a];
    }
  }
}
