#!/bin/bash
# Writes the rclcpp-style umbrella structs that rosidl generates for services and actions whose IDL
# holds all their structs in one file (idlc emits only the flat classes):
#   <pkg>/srv/<Name>_cyclone.hpp with <Name>_Request and <Name>_Response
#     -> <pkg>/srv/<name>.hpp: struct <Name> { using Request; using Response; };
#   <pkg>/action/<Name>_cyclone.hpp with <Name>_Goal ... <Name>_FeedbackMessage
#     -> <pkg>/action/<name>.hpp: struct <Name>_SendGoal, struct <Name>_GetResult (services) and
#        struct <Name> { using Goal; using Result; using Feedback; struct Impl { SendGoalService,
#        GetResultService, FeedbackMessage, CancelGoalService, GoalStatusMessage }; }
#        as rclcpp_action expects.
# Services split into <Name>_Request.idl/<Name>_Response.idl get theirs from update_headers.sh.
# Header-only: nothing changes in the compiled libraries. Idempotent. Usage: add_interface_umbrellas.sh DIR
set -euo pipefail
folder_path=${1:-$(pwd)}

camel_to_snake() {
  echo "$1" | sed -E 's/([A-Z]+)([A-Z][a-z])/\1_\2/g' | sed -E 's/([a-z0-9])([A-Z])/\1_\2/g' | tr '[:upper:]' '[:lower:]'
}

has_class() {  # file class
  grep -qE "^[[:space:]]*class[[:space:]]+$2([[:space:]]|\{|$)" "$1"
}

# rosidl's SharedPtr/ConstSharedPtr/UniquePtr in every class of such a file (update_headers.sh adds them
# only to the class named like the file).
add_pointer_aliases() {  # file
  grep -q "using SharedPtr" "$1" && return 0
  local tmp
  tmp=$(mktemp)
  awk '
    /^class [A-Za-z0-9_]+[[:space:]]*$/ { cls = $2 }
    /^public:/ && cls != "" {
      print
      print "    using SharedPtr = std::shared_ptr<" cls ">;"
      print "    using ConstSharedPtr = std::shared_ptr<const " cls ">;"
      print "    using UniquePtr = std::unique_ptr<" cls ">;"
      cls = ""
      next
    }
    { print }
  ' "$1" >"$tmp"
  grep -q "#include <memory>" "$tmp" || sed -i '0,/^#include/s//#include <memory>\n#include/' "$tmp"
  cat "$tmp" >"$1"
  rm -f "$tmp"
}

find "$folder_path" -type f -name "*_cyclone.hpp" | sort | while read -r cyclone; do
  base=$(basename "$cyclone" _cyclone.hpp)
  dir=$(dirname "$cyclone")
  kind=$(basename "$dir")
  pkg=$(basename "$(dirname "$dir")")
  snake=$(camel_to_snake "$base")
  target=$dir/$snake.hpp
  guard=$(echo "${pkg}__${kind}__${snake}_HPP" | tr '[:lower:]' '[:upper:]')
  case $kind in
    srv)
      [[ $base == *_Request || $base == *_Response ]] && continue
      has_class "$cyclone" "${base}_Request" && has_class "$cyclone" "${base}_Response" || continue
      add_pointer_aliases "$cyclone"
      [[ -f $target ]] && grep -q "struct $base\b" "$target" && continue
      cat >"$target" <<EOF
#ifndef ${guard}
#define ${guard}

#include "dds/dds.hpp"
#include "${base}_cyclone.hpp"

namespace ${pkg}
{
namespace ${kind}
{
struct ${base}
{
  using Request = ${pkg}::${kind}::${base}_Request;
  using Response = ${pkg}::${kind}::${base}_Response;
};
}  // namespace ${kind}
}  // namespace ${pkg}

#endif  // ${guard}
EOF
      echo "Created service umbrella: $target"
      ;;
    action)
      ok=1
      for part in Goal Result Feedback SendGoal_Request SendGoal_Response GetResult_Request GetResult_Response \
                  FeedbackMessage; do
        has_class "$cyclone" "${base}_${part}" || { ok=0; break; }
      done
      [[ $ok == 1 ]] || continue
      add_pointer_aliases "$cyclone"
      [[ -f $target ]] && grep -q "struct $base\b" "$target" && continue
      cat >"$target" <<EOF
#ifndef ${guard}
#define ${guard}

#include "dds/dds.hpp"
#include "${base}_cyclone.hpp"
#include "action_msgs/msg/goal_status_array.hpp"
#include "action_msgs/srv/cancel_goal.hpp"

namespace ${pkg}
{
namespace ${kind}
{
struct ${base}_SendGoal
{
  using Request = ${pkg}::${kind}::${base}_SendGoal_Request;
  using Response = ${pkg}::${kind}::${base}_SendGoal_Response;
};

struct ${base}_GetResult
{
  using Request = ${pkg}::${kind}::${base}_GetResult_Request;
  using Response = ${pkg}::${kind}::${base}_GetResult_Response;
};

struct ${base}
{
  using Goal = ${pkg}::${kind}::${base}_Goal;
  using Result = ${pkg}::${kind}::${base}_Result;
  using Feedback = ${pkg}::${kind}::${base}_Feedback;

  struct Impl
  {
    using SendGoalService = ${pkg}::${kind}::${base}_SendGoal;
    using GetResultService = ${pkg}::${kind}::${base}_GetResult;
    using FeedbackMessage = ${pkg}::${kind}::${base}_FeedbackMessage;
    using CancelGoalService = action_msgs::srv::CancelGoal;
    using GoalStatusMessage = action_msgs::msg::GoalStatusArray;
  };
};
}  // namespace ${kind}
}  // namespace ${pkg}

#endif  // ${guard}
EOF
      echo "Created action umbrella: $target"
      ;;
  esac
done
