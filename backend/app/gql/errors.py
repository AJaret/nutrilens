import logging

from graphql import GraphQLError
from strawberry.extensions import MaskErrors

logger = logging.getLogger(__name__)

INTERNAL_ERROR_MESSAGE = "Internal server error"


def app_error(message: str, code: str) -> GraphQLError:
    return GraphQLError(message, extensions={"code": code})


def should_mask_error(error: GraphQLError) -> bool:
    # Syntax/validation errors have no original error; app errors wrap a GraphQLError.
    # Anything else is unexpected and must not leak SQL or internals.
    original = error.original_error
    return original is not None and not isinstance(original, GraphQLError)


def log_unexpected_errors(errors: list[GraphQLError]) -> None:
    # Never log str(error): it embeds the failing source line and coerced input values,
    # which carry plaintext passwords for login and register.
    for error in errors:
        if should_mask_error(error):
            logger.error("Unexpected resolver error", exc_info=error.original_error)


class MaskUnexpectedErrors(MaskErrors):
    def anonymise_error(self, error: GraphQLError) -> GraphQLError:
        masked = super().anonymise_error(error)
        masked.extensions = {"code": "INTERNAL_SERVER_ERROR"}
        return masked


def mask_errors_extension() -> MaskUnexpectedErrors:
    return MaskUnexpectedErrors(should_mask_error=should_mask_error, error_message=INTERNAL_ERROR_MESSAGE)
