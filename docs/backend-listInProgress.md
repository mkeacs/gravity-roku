# Sugestão para o backend: `watchProgress.listInProgress`

Hoje o "Continuar assistindo" do app Roku é montado com **4 requisições**:

1. `videos.getWatchHistory(100)`
2. `watchProgress.getBatchProgress`
3. `videos.getById` em lote
4. `videos.getSeriesById` em lote

Se o servidor estiver sem o histórico, o app usa a lista local da Roku (últimos 20 vídeos tocados).

Esse endpoint é **opcional**. Ele troca as 4 requisições por uma só, devolve só o que está em
andamento e deixa a Home mais rápida. **O app já está pronto:** a cada abertura ele chama
`watchProgress.listInProgress` uma vez. Se a resposta for `NOT_FOUND`, como acontece hoje,
o app usa o caminho acima. Depois que o endpoint existir, o app passa a usá-lo sem precisar
de nenhuma alteração.

## Contrato esperado

Consulta tRPC (GET), usuário autenticado:

```
watchProgress.listInProgress  input: { limit?: number }   (padrão 20, máx. 50)
```

Resposta (array, mais recente primeiro, só itens **não concluídos**):

```json
[
  {
    "videoId": 139051,
    "currentTime": 1234,
    "totalDuration": 3582,
    "updatedAt": "2026-11-16T20:15:00.000Z",
    "video": {
      "id": 139051,
      "title": "Stick or Twist",
      "posterUrl": "/posters/terra-da-m-fia-poster.jpg",
      "backdropUrl": "/backdrops/terra-da-m-fia-backdrop.jpg",
      "mediaType": "series",
      "resolution": "1080p",
      "seriesId": 6469,
      "seasonNumber": 1,
      "episodeNumber": 1,
      "seriesTitle": "Terra da Máfia",
      "seriesPosterUrl": "/posters/terra-da-m-fia-poster.jpg"
    }
  }
]
```

O app lê esses campos em `Gravity_mapServerProgressItem` (`components/api/GravityAdapter.brs`).
Para episódios, ele mostra o nome e o pôster da série, com "T1:E1" no selo.

**Recomendação:** devolver apenas o episódio mais recente de cada série, para a fileira não
ficar cheia de episódios da mesma série.

## Implementação (Node/Express + tRPC + Drizzle/MySQL)

Os nomes de tabelas e colunas abaixo são **suposições**: ajuste ao seu schema. A ideia é
a mesma em Prisma ou SQL puro.

```ts
// server/routers/watchProgress.ts  (adicione dentro do router existente)
import { z } from "zod";
import { and, desc, eq, sql } from "drizzle-orm";
import { protectedProcedure } from "../trpc";
import { watchProgress, videos, series } from "../db/schema";

export const listInProgress = protectedProcedure
  .input(z.object({ limit: z.number().int().min(1).max(50).optional() }).optional())
  .query(async ({ ctx, input }) => {
    const limit = input?.limit ?? 20;

    const rows = await ctx.db
      .select({
        videoId: watchProgress.videoId,
        currentTime: watchProgress.currentTime,
        totalDuration: watchProgress.totalDuration,
        updatedAt: watchProgress.updatedAt,
        video: {
          id: videos.id,
          title: videos.title,
          posterUrl: videos.posterUrl,
          backdropUrl: videos.backdropUrl,
          mediaType: videos.mediaType,
          resolution: videos.resolution,
          seriesId: videos.seriesId,
          seasonNumber: videos.seasonNumber,
          episodeNumber: videos.episodeNumber,
        },
        seriesTitle: series.title,
        seriesPosterUrl: series.posterUrl,
      })
      .from(watchProgress)
      .innerJoin(videos, eq(videos.id, watchProgress.videoId))
      .leftJoin(series, eq(series.id, videos.seriesId))
      .where(
        and(
          eq(watchProgress.userId, ctx.user.id),
          eq(watchProgress.completed, false),
          sql`${watchProgress.currentTime} > 10`,
        ),
      )
      .orderBy(desc(watchProgress.updatedAt))
      .limit(limit * 3); // folga para o filtro por série abaixo

    // Só o episódio mais recente de cada série
    const seen = new Set<number>();
    const result = [];
    for (const r of rows) {
      const sid = r.video.seriesId;
      if (sid != null) {
        if (seen.has(sid)) continue;
        seen.add(sid);
      }
      result.push({
        videoId: r.videoId,
        currentTime: r.currentTime,
        totalDuration: r.totalDuration,
        updatedAt: r.updatedAt,
        video: { ...r.video, seriesTitle: r.seriesTitle, seriesPosterUrl: r.seriesPosterUrl },
      });
      if (result.length >= limit) break;
    }
    return result;
  });
```

Registre no router:

```ts
export const watchProgressRouter = router({
  // ...procedimentos existentes (getProgress, getBatchProgress, saveProgress, markCompleted)
  listInProgress,
});
```

Para testar:

```
GET /api/trpc/watchProgress.listInProgress?batch=1&input={"0":{"json":{"limit":20}}}
```

O input precisa ir com URL-encode e com o cookie de sessão. A resposta deve ser
`[{"result":{"data":{"json":[ ... ]}}}]`.

**Índice recomendado** (MySQL):

```sql
CREATE INDEX idx_watch_progress_user_updated
  ON watch_progress (user_id, completed, updated_at DESC);
```
