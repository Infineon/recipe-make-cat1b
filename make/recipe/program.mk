################################################################################
# \file program.mk
#
# \brief
# This make file is called recursively and is used to build the
# resources file system. It is expected to be run from the example directory.
#
################################################################################
# \copyright
# Copyright (c) 2018-2026, Infineon Technologies AG, or an affiliate of
# Infineon Technologies AG. All rights reserved.
# SPDX-License-Identifier: Apache-2.0
#
# Licensed under the Apache License, Version 2.0 (the "License");
# you may not use this file except in compliance with the License.
# You may obtain a copy of the License at
#
#     http://www.apache.org/licenses/LICENSE-2.0
#
# Unless required by applicable law or agreed to in writing, software
# distributed under the License is distributed on an "AS IS" BASIS,
# WITHOUT WARRANTIES OR CONDITIONS OF ANY KIND, either express or implied.
# See the License for the specific language governing permissions and
# limitations under the License.
################################################################################

ifeq ($(WHICHFILE),true)
$(info Processing $(lastword $(MAKEFILE_LIST)))
endif

_MTB_RECIPE__ADVANCED_PROGRAM_SUPPORTS_JLINK:=true
include $(MTB_TOOLS__RECIPE_DIR)/make/recipe/program_common.mk

_MTB_RECIPE__GDB_ARGS=$(MTB_TOOLS__RECIPE_DIR)/make/scripts/gdbinit

_MTB_RECIPE__OPENOCD_DEBUG_PREFIX=$(_MTB_RECIPE__OPENOCD_CHIP_NAME).cm33 configure -rtos auto -rtos-wipe-on-reset-halt 1; gdb_breakpoint_override hard;

ifeq ($(TOOLCHAIN),A_Clang)
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(MTB_RECIPE__LAST_CONFIG_DIR)/$(APPNAME).bin $(TOOLCHAIN_VECT_BASE_CM33)
else
_MTB_RECIPE__OPENOCD_SYMBOL_IMG=$(_MTB_RECIPE__LAST_CONFIG_TARG_FILE)
ifneq (,$(_MTB_RECIPE__IS_DIE_PSC3))
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(_MTB_RECIPE__LAST_CONFIG_PROG_FILE)
else
ifeq ($(APPTYPE),ram)
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(MTB_RECIPE__LAST_CONFIG_DIR)/$(APPNAME).bin
else
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(MTB_RECIPE__LAST_CONFIG_DIR)/$(APPNAME).final.hex
endif #ifeq ($(APPTYPE),ram)
endif #ifneq (,$(_MTB_RECIPE__IS_DIE_PSC3))
endif #($(TOOLCHAIN),A_Clang)

# Use combiner-signer hex file if specified
_MTB_RECIPE__COMBINE_SIGN_IDX=$(lastword $(MTB_COMBINE_SIGN_$(notdir $(realpath $(MTB_TOOLS__PRJ_DIR)))_HEX_FILES))
ifneq ($(MTB_COMBINE_SIGN_$(_MTB_RECIPE__COMBINE_SIGN_IDX)_HEX_PATH),)
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(MTB_COMBINE_SIGN_$(_MTB_RECIPE__COMBINE_SIGN_IDX)_HEX_PATH)
endif

# Multi-core application programming: always use combined HEX image
ifneq ($(_MTB_RECIPE__APP_HEX_FILE),)
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(_MTB_RECIPE__APP_HEX_FILE)
endif

# Use custom HEX image when PROG_FILE was provided by the user
ifneq ($(PROG_FILE),)
_MTB_RECIPE__OPENOCD_PROGRAM_IMG=$(PROG_FILE)
endif

ifeq ($(APPTYPE),ram)
# RAM specifics
ifeq ($(filter erase,$(MAKECMDGOALS)),erase)
$(call mtb__error, Unable to proceed. program and erase is not supported for APPTYPE=$(APPTYPE))
endif
_MTB_RECIPE_APP_LOAD_ADDR=0x20004200
_MTB_RECIPE_APP_SP=$(_MTB_RECIPE_APP_LOAD_ADDR)
_MTB_RECIPE_APP_PC=$(shell printf "0x%x" $$(($(_MTB_RECIPE_APP_LOAD_ADDR) + 0x04)))
ifneq (,$(_MTB_RECIPE__IS_DIE_PSC3))
ifneq ($(filter NON_SECURE,$(VCORE_ATTRS)),)
_MTB_RECIPE_OPENOCD_PREPARE_APP=init; reset init; load_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); load_image $(_MTB_RECIPE__PREBUILT_SECURE_APP); reg pc [mrw 0x34000004];
else
_MTB_RECIPE_OPENOCD_PREPARE_APP=init; reset init; load_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); reg pc [mrw 0x34000004];
endif #($(filter NON_SECURE,$(VCORE_ATTRS)),)
else #(,$(_MTB_RECIPE__IS_DIE_PSC3))
# 20829
_MTB_RECIPE_OPENOCD_PREPARE_APP=init; reset init; load_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG) $(_MTB_RECIPE_APP_LOAD_ADDR); reg sp [mrw $(_MTB_RECIPE_APP_SP)]; reg pc [mrw $(_MTB_RECIPE_APP_PC)];
endif #(,$(_MTB_RECIPE__IS_DIE_PSC3))
_MTB_RECIPE_OPENOCD_DEBUG=$(_MTB_RECIPE__OPENOCD_DEBUG_PREFIX) $(_MTB_RECIPE_OPENOCD_PREPARE_APP)
_MTB_RECIPE_OPENOCD_PROGRAM=$(_MTB_RECIPE_OPENOCD_PREPARE_APP) resume; exit;

else #($(APPTYPE),ram)
# Flash specifics
_MTB_RECIPE_OPENOCD_ERASE=init; reset init; erase_all; exit;
_MTB_RECIPE_OPENOCD_DEBUG=$(_MTB_RECIPE__OPENOCD_DEBUG_PREFIX) init; reset init;
ifeq (,$(_MTB_RECIPE__IS_MULTI_CORE_APPLICATION))
ifneq ($(filter NON_SECURE,$(VCORE_ATTRS)),)
_MTB_RECIPE__PREBUILT_SECURE_APP_PROGRAM_CMD:=flash write_image erase $(_MTB_RECIPE__PREBUILT_SECURE_APP)
endif
endif
ifeq ($(VS_ERASE),1)
ifeq ($(SS_CONFIG),1)
# program application, program static section
_MTB_RECIPE_OPENOCD_PROGRAM=program $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG) verify; program $(MTB_TOOLS__OUTPUT_CONFIG_DIR)/$(SS_BIN_FILE) $(SS_START_LMA) verify reset exit;
_MTB_RECIPE__OPENOCD_ADDITIONAL_IMG=LoadFile $(MTB_TOOLS__OUTPUT_CONFIG_DIR)/$(SS_BIN_FILE) $(SS_START_LMA) reset
else
# Read static section, program application and restore static section
_MTB_RECIPE_OPENOCD_PROGRAM=init; reset init; cmsis_flash init; flash read_bank 0 s.bin $(SS_START_OFFSET) $(SS_SIZE); program $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG) verify; program s.bin $(SS_START_LMA) verify reset exit;
endif #($(SS_CONFIG),1)
else #($(VS_ERASE),1)
ifeq ($(SS_CONFIG),1)
# program application, program static section
_MTB_RECIPE_OPENOCD_PROGRAM=program $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG) verify; program $(MTB_TOOLS__OUTPUT_CONFIG_DIR)/$(SS_BIN_FILE) $(SS_START_LMA) verify reset exit;
_MTB_RECIPE__OPENOCD_ADDITIONAL_IMG=LoadFile $(MTB_TOOLS__OUTPUT_CONFIG_DIR)/$(SS_BIN_FILE) $(SS_START_LMA) reset
else
# program application only
ifeq ($(ERASE_OPTION),skip)
_MTB_RECIPE_OPENOCD_PROGRAM=init; reset init; flash write_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); verify_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); reset run; shutdown;
else ifeq ($(ERASE_OPTION),chip)
_MTB_RECIPE_JLINK_CMDFILE_ERASE=Erase
_MTB_RECIPE_OPENOCD_PROGRAM=init; reset init; erase_all; flash write_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); verify_image $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); reset run; shutdown;
else #($(ERASE_OPTION),skip)
ifneq (,$(_MTB_RECIPE__IS_DIE_PSC3))
ifneq ($(filter NON_SECURE,$(VCORE_ATTRS)),)
_MTB_RECIPE_OPENOCD_PROGRAM=init; reset init; flash write_image erase $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); $(_MTB_RECIPE__PREBUILT_SECURE_APP_PROGRAM_CMD); reset run; shutdown;
else
_MTB_RECIPE_OPENOCD_PROGRAM=init; reset init; flash write_image erase $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG); reset run; shutdown;
endif #($(filter NON_SECURE,$(VCORE_ATTRS)),)
else
_MTB_RECIPE_OPENOCD_PROGRAM=program $(_MTB_RECIPE__OPENOCD_PROGRAM_IMG) verify reset exit;
endif #(,$(_MTB_RECIPE__IS_DIE_PSC3))
endif #($(ERASE_OPTION),skip)
endif #($(SS_CONFIG),1)
endif #($(VS_ERASE),1)
endif #($(APPTYPE),ram)

_MTB_RECIPE__OPENOCD_ERASE_ARGS=$(_MTB_RECIPE__OPENOCD_SCRIPTS) $(_MTB_RECIPE__OPENOCD_QSPI) -c "set DEBUG_CERTIFICATE $(CY_DBG_CERTIFICATE_PATH)" -c \
					"$(_MTB_RECIPE__OPENOCD_QSPI_FLASHLOADER); $(_MTB_RECIPE__OPENOCD_INTERFACE) $(_MTB_RECIPE__OPENOCD_PROBE_SERIAL) transport select $(_MTB_RECIPE__PROBE_INTERFACE); $(MTB_RECIPE__OPENOCD_PRECONFIG); $(_MTB_RECIPE__OPENOCD_TARGET) $(_MTB_RECIPE_OPENOCD_CUSTOM_COMMAND) $(_MTB_RECIPE_OPENOCD_ERASE)"
_MTB_RECIPE__OPENOCD_PROGRAM_ARGS=$(_MTB_RECIPE__OPENOCD_SCRIPTS) $(_MTB_RECIPE__OPENOCD_QSPI) -c "set DEBUG_CERTIFICATE $(CY_DBG_CERTIFICATE_PATH)" -c \
					"$(_MTB_RECIPE__OPENOCD_QSPI_FLASHLOADER); $(_MTB_RECIPE__OPENOCD_INTERFACE) $(_MTB_RECIPE__OPENOCD_PROBE_SERIAL) transport select $(_MTB_RECIPE__PROBE_INTERFACE); $(MTB_RECIPE__OPENOCD_PRECONFIG); $(_MTB_RECIPE__OPENOCD_TARGET) $(_MTB_RECIPE_OPENOCD_CUSTOM_COMMAND) $(_MTB_RECIPE_OPENOCD_PROGRAM)"
_MTB_RECIPE__OPENOCD_DEBUG_ARGS=$(_MTB_RECIPE__OPENOCD_SCRIPTS) $(_MTB_RECIPE__OPENOCD_QSPI) -c "set DEBUG_CERTIFICATE $(CY_DBG_CERTIFICATE_PATH)" -c \
					"$(_MTB_RECIPE__OPENOCD_QSPI_FLASHLOADER); $(_MTB_RECIPE__OPENOCD_INTERFACE) $(_MTB_RECIPE__OPENOCD_PROBE_SERIAL) transport select $(_MTB_RECIPE__PROBE_INTERFACE); $(MTB_RECIPE__OPENOCD_PRECONFIG); $(_MTB_RECIPE__OPENOCD_TARGET) $(_MTB_RECIPE_OPENOCD_CUSTOM_COMMAND) $(_MTB_RECIPE_OPENOCD_DEBUG)"


# JLink program / erase parameters
ifneq (,$(_MTB_RECIPE__IS_DIE_CYW20829))
_MTB_RECIPE__JLINK_ENABLE_EXT_MEM_ERASE:=exec EnableEraseAllFlashBanks
_MTB_RECIPE__JLINK_LOAD_OFFSET:=
else
_MTB_RECIPE__JLINK_LOAD_OFFSET:=0
endif
_MTB_RECIPE__JLINK_DEVICE_CFG_PROGRAM=$(_MTB_RECIPE__JLINK_DEVICE_CFG)
_MTB_RECIPE__JLINK_DEBUG_ARGS=-if $(_MTB_RECIPE__PROBE_INTERFACE) -device $(_MTB_RECIPE__JLINK_DEVICE_CFG) -endian little -speed auto -port 2334 -swoport 2335 -telnetport 2336 -vd -ir -localhostonly 1 -singlerun -strict -timeout 0 -nogui

CY_QSPI_FLM_DIR_OUTPUT?=$(CY_QSPI_FLM_DIR)

# Advanced Programming extra arguments
# Use CY_DBG_CERTIFICATE_PATH if user-provided; otherwise default based on project structure.
_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM:=$(CY_DBG_CERTIFICATE_PATH)
ifeq ($(_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM),)
ifneq (,$(_MTB_RECIPE__IS_DIE_PSC3))
_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM:=./packets/debug_token.bin
ifneq (,$(_MTB_RECIPE__IS_MULTI_CORE_APPLICATION))
_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM:=../packets/debug_token.bin
endif
else
_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM:=./packets/debug_cert.bin
endif
endif
_MTB_RECIPE__ADVANCED_PROGRAM_EXTRA_ARGS:=--debug-cert="$(call mtb__path_normalize,$(_MTB_RECIPE__DBG_CERT_FOR_ADVANCED_PROGRAM))"
ifneq (,$(_MTB_RECIPE__IS_DIE_CYW20829))
_MTB_RECIPE__ADVANCED_PROGRAM_EXTRA_ARGS+=--qspi-flm "$(call mtb__path_normalize,$(patsubst %/,%,$(CY_QSPI_FLM_DIR_OUTPUT))/CYW208xx_SMIF.FLM)"
endif

# For J-Link, mtb-programmer accepts the J-Link device alias in place of the MPN.
# --debug-cert and --qspi-flm are supported for J-Link as well, so the extra
# arguments are identical to the KitProg3 ones.
ifeq ($(_MTB_RECIPE__PROGRAM_INTERFACE_SUBDIR),JLink)
_MTB_RECIPE__ADVANCED_PROGRAM_MPN:=$(_MTB_RECIPE__JLINK_DEVICE_CFG)
endif

