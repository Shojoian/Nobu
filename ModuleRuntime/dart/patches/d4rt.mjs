// Changes Kura makes to d4rt 0.2.6 (MIT, https://github.com/kodjodevf/d4rt) before dart2js builds
// it. build.mjs copies the package from the pub cache, applies these, and builds from the copy.
// Each `find` must appear exactly once, so a new d4rt version fails the build instead of
// silently skipping a change.

export const version = '0.2.6';

export const edits = [
  {
    // An await inside a larger return expression, as in `return (await client.get(url)).body;`,
    // returned what was awaited (the response) instead of the whole expression (its body).
    file: 'lib/src/callable.dart',
    find: `    Logger.warn(
      "_determineNextNodeAfterAwait - Unhandled await context: \${awaitContextNode.runtimeType} (suspension from: \${nodeThatCausedSuspension.runtimeType}). Stopping state machine.",
    );
    return null; // Default stop state machine
  }
`,
    replace: `    final returned = _completeEnclosingReturn(
      visitor,
      state,
      nodeThatCausedSuspension,
      currentExecutionEnvironment,
    );
    if (returned) return null; // The function has returned.

    Logger.warn(
      "_determineNextNodeAfterAwait - Unhandled await context: \${awaitContextNode.runtimeType} (suspension from: \${nodeThatCausedSuspension.runtimeType}). Stopping state machine.",
    );
    return null; // Default stop state machine
  }

  // Kura: when the await was part of a return statement's expression (or an arrow body), works
  // out the whole expression with the awaited value in place of the await, and completes the
  // function with it. Only for an expression with a single await, outside try statements.
  static bool _completeEnclosingReturn(
    InterpreterVisitor visitor,
    AsyncExecutionState state,
    AstNode from,
    Environment environment,
  ) {
    AstNode? node = from;
    while (node != null && node is! Statement && node is! FunctionBody) {
      node = node.parent;
    }
    final Expression? expression = node is ReturnStatement
        ? node.expression
        : node is ExpressionFunctionBody
        ? node.expression
        : null;
    if (expression == null || _findEnclosingTryStatement(node) != null) return false;
    var awaits = 0;
    void count(Object entity) {
      if (entity is AwaitExpression) awaits++;
      if (entity is FunctionExpression) return; // Its awaits are its own.
      if (entity is AstNode) {
        for (final child in entity.childEntities) {
          count(child);
        }
      }
    }

    count(expression);
    if (awaits != 1) return false;
    final previousAsyncState = visitor.currentAsyncState;
    final previousMode = state.isInvocationResumptionMode;
    final previousEnvironment = visitor.environment;
    Object? value;
    try {
      visitor.currentAsyncState = state;
      state.isInvocationResumptionMode = true;
      visitor.environment = environment;
      value = expression.accept<Object?>(visitor);
    } catch (error, stackTrace) {
      if (!state.completer.isCompleted) state.completer.completeError(error, stackTrace);
      return true;
    } finally {
      state.isInvocationResumptionMode = previousMode;
      visitor.currentAsyncState = previousAsyncState;
      visitor.environment = previousEnvironment;
    }
    if (value is AsyncSuspensionRequest) return false;
    if (!state.completer.isCompleted) state.completer.complete(value);
    return true;
  }
`,
  },
];
