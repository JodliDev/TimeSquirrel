//Thanks to https://github.com/kysely-org/kysely/issues/123#issuecomment-2932307221

import {
	KyselyPlugin,
	OperationNodeTransformer,
	PluginTransformQueryArgs,
	PluginTransformResultArgs, PrimitiveValueListNode,
	QueryResult,
	RootOperationNode,
	UnknownRow, ValueNode
} from "kysely";

/**
 * A Kysely plugin designed to handle SQLite-specific transformation of boolean values within queries and results.
 * Uses {@link SqliteBooleanTransformer}
 * @see https://github.com/kysely-org/kysely/issues/123#issuecomment-2932307221
 */
export class SqliteBooleanPlugin implements KyselyPlugin {
	readonly #transformer = new SqliteBooleanTransformer();
	
	transformQuery(args: PluginTransformQueryArgs): RootOperationNode {
		return this.#transformer.transformNode(args.node);
	}
	
	transformResult(args: PluginTransformResultArgs): Promise<QueryResult<UnknownRow>> {
		return Promise.resolve(args.result);
	}
}

/**
 * A transformer class that extends `OperationNodeTransformer` to handle the serialization
 * of boolean values for SQLite. This class primarily modifies how boolean values are
 * represented within SQL operations, ensuring they are converted to SQLite-compatible
 * integer representations (1 or 0).
 *
 * Used by {@link SqliteBooleanPlugin}
 * @see https://github.com/kysely-org/kysely/issues/123#issuecomment-2932307221
 */
class SqliteBooleanTransformer extends OperationNodeTransformer {
	override transformValue(node: ValueNode): ValueNode {
		return {
			...super.transformValue(node),
			value: this.serialize(node.value),
		};
	}
	
	transformPrimitiveValueList(node: PrimitiveValueListNode): PrimitiveValueListNode {
		return {
			...super.transformPrimitiveValueList(node),
			values: node.values.map(value => this.serialize(value)),
		};
	}
	
	private serialize(value: unknown) {
		return typeof value === "boolean" ? (value ? 1 : 0) : value;
	}
}