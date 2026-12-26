<template>
  <div
    class="login-container relative h-full w-full flex flex-justify-center flex-items-center bg-center-top bg-no-repeat dark:bg-#101628"
  >
    <header class="press"><b>◎ 静安一公里</b><span>✳</span><i>The Jing’an Press</i><small>SHANGHAI　 /　 VOL. 01</small></header>
    <div class="street">
      <div class="tag">JING’AN　/　1 KM</div>
      <div class="points">
        <span class="pin first">里弄放映室</span>
        <span class="pin second">公园南门</span>
        <span class="pin third">北巷小院</span>
      </div>
      <div class="credits">街区示意图 · 模拟场馆　 OpenFreeMap · © OpenMapTiles · <a href="https://www.openstreetmap.org/copyright" target="_blank" rel="noopener">© OpenStreetMap contributors</a></div>
    </div>
    <el-card
      class="z-1 w-100 <sm:w-83 !rounded-4% !border-none !bg-transparent"
    >
      <h3
        class="welcome"
        type="primary"
      >
        登录 <i>Sign in</i>
      </h3>
      <el-form
        ref="formRef"
        :model="baseForm"
        :show-message="false"
        :rules="formRules"
        class="mt-6"
        autocomplete="off"
        size="large"
        @validate="validate"
      >
        <el-form-item prop="username">
          <el-input
            v-model="baseForm.username"
            :placeholder="$t('login.usernamePlaceholder')"
          />
        </el-form-item>
        <el-form-item prop="password">
          <el-input
            v-model="baseForm.password"
            show-password
            autocomplete="new-password"
            :placeholder="$t('login.passwordPlaceholder')"
          />
        </el-form-item>
        <el-form-item prop="captchaValue">
          <el-input
            v-model="baseForm.captchaValue"
            class="captcha"
            :placeholder="$t('login.verifyCode')"
          >
            <template #append>
              <Captcha
                ref="codeRef"
                v-model="baseForm.uuid"
                class="h-full w-full"
              />
            </template>
          </el-input>
        </el-form-item>
        <div
          v-if="validErrmsg"
          class="el-alert el-alert--error is-light justify-center !mb-16px"
        >
          {{ validErrmsg }}
        </div>
        <el-form-item>
          <el-button
            class="w-full"
            type="primary"
            :loading="loading"
            @click="doLogin(false)"
          >
            {{ $t("login.login") }}
          </el-button>
        </el-form-item>
        <el-form-item v-if="ldap">
          <el-button
            :loading="loading"
            @click="doLogin(true)"
            class="w-full"
          >
            {{ $t("login.ldap") }}</el-button
          >
        </el-form-item>
      </el-form>
    </el-card>
    <div class="press-foot"><span>静安寺城市活动地图　 /　 展览 · 演出 · 市集</span><Bottom /></div>
  </div>
</template>
<script setup>
import { ref, computed, unref } from "vue";
import { defineRouteMeta, useLogin, Captcha, useGet } from "@kesplus/kesplus";
import Bottom from "./components/bottom.vue";
const formRef = ref();
const errs = ref({});
const codeRef = ref();
defineRouteMeta({
  layout: {
    navigation: null,
  },
});
defineOptions({
  name: "CustomerLoginPage",
});
const { baseForm, formRules, loading, doLogin, ldap, error } = useLogin(
  formRef,
  codeRef
);
const validate = (prop, isValid, message) => {
  if (!isValid) {
    errs.value[prop] = message;
  } else {
    delete errs.value[prop];
  }
};
const validErrmsg = computed(() => {
  const keys = Object.keys(errs.value);
  if (keys.length) {
    return errs.value[keys.at(keys.length - 1)];
  }

  if (unref(error)) {
    return unref(error);
  }
  return false;
});
</script>

<style lang="scss" scoped>
.login-container {
  --blue:var(--ja-blue,#193ea5);--orange:var(--ja-orange,#ff5424);--paper:var(--ja-paper,#f8f6ed);
  --el-color-primary:var(--blue);--el-border-radius-base:0px;
  display:grid!important;grid-template-columns:minmax(0,1.7fr) minmax(370px,1fr);
  grid-template-rows:auto 1fr auto;height:100dvh!important;overflow:auto;
  padding:0 3vw;background:var(--paper)!important;color:var(--blue);
}
.press,.press-foot{grid-column:1/-1;display:flex;align-items:center;gap:16px;flex-wrap:wrap}
.press{border-bottom:4px double;padding:18px 0}
.press b{font:700 clamp(26px,3.5vw,54px) SimSun,serif}
.press span{color:var(--orange);font-size:34px}
.press i,.welcome i{font:italic bold clamp(17px,2vw,28px) Georgia,serif}
.press small{margin-left:auto;letter-spacing:2px}
.street{align-self:stretch;position:relative;overflow:hidden;border-right:1px solid;background:#e9e9df url('/jingan-streets.svg') center/cover}
.tag,.credits{position:absolute;left:16px;padding:6px 10px;background:var(--paper)}
.tag{top:16px;border:1px solid;font:bold italic 16px Georgia}
.credits{bottom:16px;font-size:11px}
.pin{position:absolute;background:var(--blue);padding:4px 10px;color:white;font-size:14px;isolation:isolate}
.pin::before,.pin::after{content:'';position:absolute;left:50%;top:calc(100% + 21px);transform:translate(-50%,-50%);border-radius:50%}
.pin::before{z-index:-1;width:clamp(120px,19vw,310px);aspect-ratio:1;background:radial-gradient(#fb5722 1.6px,transparent 2px) 0 0/5px 5px;mask-image:radial-gradient(black,transparent 70%)}
.pin::after{background:var(--blue);width:17px;height:17px;border:3px solid white;outline:1px solid var(--blue)}
.street{container-type:size}
.points{position:absolute;left:50%;top:50%;transform:translate(-50%,-50%);width:max(100cqw,142.857143cqh);aspect-ratio:10/7;pointer-events:none}
.pin{transform:translate(-50%,calc(-100% - 21px))}
.first{top:54%;left:31.4%}.second{top:61.571429%;left:54.4%}.third{top:20.571429%;left:41.7%}
.login-container :deep(.el-card){width:min(82%,410px)!important;justify-self:center;box-shadow:none!important;border:0!important;background:transparent!important}
.welcome{color:var(--blue);font:700 36px SimSun,serif;border-bottom:1px solid;padding-bottom:18px}
.welcome i{font-size:20px;margin-left:7px}
.login-container :deep(.el-input__wrapper){background:#fffef8;border-radius:0;box-shadow:0 0 0 1px #a3abc0 inset;min-height:46px}
.login-container :deep(.el-input__wrapper.is-focus){box-shadow:0 0 0 2px var(--blue) inset}
.login-container :deep(.el-button--primary){background:var(--blue);border:0;height:46px}
.press-foot{justify-content:space-between;border-top:3px double;padding:14px 0;font-size:12px}
.press-foot :deep(.absolute){position:static;height:auto;padding:0}
@media(max-width:760px){
 .login-container{grid-template-columns:1fr;grid-template-rows:auto 160px 1fr auto}
 .street{border:0}.third,.tag,.press small{display:none}
 .credits{font-size:9px;left:0;bottom:0}.press{gap:6px}.press-foot{gap:4px}
 .login-container :deep(.el-card){width:min(100%,410px)!important}
}
.captcha :deep(.el-input-group__append) {
  padding: 0;
}
</style>
