<template>
  <JinganPreview />
</template>
<script setup>
import { defineRouteMeta } from "@kesplus/kesplus";
import JinganPreview from "../components/JinganPreview.vue";
defineOptions({
  name: "UserHome",
});
</script>
<script>
defineRouteMeta({
  name: "home",
  title: "静安一公里",
  "keep-alive": false,
  icon: "HomeFilled",
  isAffix: true,
});
</script>
