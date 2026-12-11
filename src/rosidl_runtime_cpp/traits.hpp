#ifndef ROSIDL_RUNTIME_CPP__TRAITS_HPP_
#define ROSIDL_RUNTIME_CPP__TRAITS_HPP_

#include <type_traits>

#include "dds/topic/TopicTraits.hpp"

template <typename T>
struct ParentTypeTraits;

namespace rosidl_generator_traits
{

template<typename...>
using void_t = void;

template<typename T, typename = void>
struct has_parent_type_traits : std::false_type
{
};

template<typename T>
struct has_parent_type_traits<T, void_t<typename ParentTypeTraits<T>::Type>> : std::true_type
{
};

template<typename T, typename = void>
struct is_message : std::integral_constant<bool,
    has_parent_type_traits<T>::value || (dds::topic::is_topic_type<T>::value != 0)>
{
};

}  // namespace rosidl_generator_traits

#endif  // ROSIDL_RUNTIME_CPP__TRAITS_HPP_
