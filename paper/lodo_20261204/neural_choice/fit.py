import numpy as np
from scipy.optimize import minimize


def encode_action(actions):
    a = np.asarray(actions, dtype=int)
    damping, coarsening = np.divmod(a, 3)
    return np.column_stack([damping / 2, coarsening / 2])


def fit(rows, model, regularization, slots, export=None):
    states, actions, controls, observed, decks = [], [], [], [], []
    for row in rows:
        ref = row['revised']
        for action, seconds in row['measured'].items():
            if action != ref:
                states.append(row['state'])
                actions.append(action)
                controls.append(ref)
                observed.append(np.log(seconds / row['measured'][ref]))
                decks.append(row['deck'])
    x = np.asarray(states)[:, slots]
    y = np.asarray(observed)
    w = np.array([1 / decks.count(d) for d in decks])
    w /= w.sum()
    center = np.average(x, axis=0, weights=w)
    scale = np.maximum(np.sqrt(np.average((x - center) ** 2, axis=0, weights=w)), 0.25)

    def data(context, candidates):
        x = np.clip((np.asarray(context)[:, slots] - center) / scale, -4, 4)
        a = encode_action(candidates)
        return x, a

    if model == 'linear':
        def design(context, candidates):
            x, a = data(context, candidates)
            features = np.column_stack([a, a[:, 0] * a[:, 1]])
            return (features[:, :, None] * np.column_stack([np.ones(len(x)), x])[:, None, :]).reshape(len(x), -1)

        z = design(states, actions) - design(states, controls)
        theta = np.linalg.solve((z.T * w) @ z + regularization * np.eye(z.shape[1]), (z.T * w) @ y)
        return lambda context, candidates: design(context, candidates) @ theta

    def design(context, candidates):
        x, a = data(context, candidates)
        return np.column_stack([x, a])

    z = design(states, actions)
    ref = design(states, controls)
    hidden = 3
    n = z.shape[1]

    def predict(theta, inp):
        weights = theta[:n * hidden].reshape(n, hidden)
        bias, out = theta[n * hidden:].reshape(2, hidden)
        return np.tanh(inp @ weights + bias) @ out

    def loss(theta):
        residual = predict(theta, z) - predict(theta, ref) - y
        return np.dot(w, residual ** 2) + regularization * np.dot(theta, theta)

    runs = [minimize(loss, np.random.default_rng(seed).normal(0, 0.2, (n + 2) * hidden), method='L-BFGS-B')
            for seed in range(4)]
    theta = min(runs, key=lambda r: r.fun).x
    if export is not None:
        export.update(feature_slots=list(slots), center=center.tolist(), scale=scale.tolist(),
                      clip=4, hidden_weights=theta[:n * hidden].reshape(n, hidden).tolist(),
                      hidden_bias=theta[n * hidden:n * hidden + hidden].tolist(),
                      output_weights=theta[-hidden:].tolist())
    return lambda context, candidates: predict(theta, design(context, candidates))
