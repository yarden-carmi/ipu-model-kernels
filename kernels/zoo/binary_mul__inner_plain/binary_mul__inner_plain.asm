{% set qfi = cr.qf_in0 ~ '.L' %}
{% set qfo = cr.qf_out0 ~ '.L' %}
{% set dsfull = cr.ds_pair ~ '.H' %}
{% set dslast = cr.ds_pair ~ '.L' %}
{% macro loadlut(table) %}
    LD.LUT 0 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 1 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 2 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 3 {{ table }} LR0 ;;
    INC LR0 1 ;; LD.LUT 4 {{ table }} LR0 ;;
    SET LR0 CR0 ;;
{% endmacro %}
{% macro store_advance(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qfo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.och }} pair_done ;;
    B oc_loop ;;
{% endmacro %}
{% macro direct(ds) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR1 ;;
    MULT.RC.VE LR1 LR1 0 LR0 {{ ds }} {{ qfi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qfo }} {{ cr.out0 }} LR4 ;;
    INC LR3 1 ; INC LR4 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.och }} pair_done ;;
    B oc_loop ;;
{% endmacro %}
{% macro zerochunk(ds) %}
    MULT.VE LR0 CR0 0 LR0 {{ ds }} {{ qfi }} ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qfo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.och }} pair_done ;;
    B oc_loop ;;
{% endmacro %}
{% macro gather_store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ qfo }} {{ cr.out0 }} LR4 ;;
    INC LR4 1 ; INC LR7 1 ;;
    BEQ LR7 {{ cr.och }} pair_done ;;
    B oc_loop ;;
{% endmacro %}
{% macro gather_load() %}
    ADD LR2 LR1 LR1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR1 ;;
    INC LR3 1 ;;
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR2 ;;
    SET LR8 CR0 ; SET LR9 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ;;
{% endmacro %}
{% macro segB(name) %}
    SET LR8 {{ cr.byte_lo }} ; SET LR9 {{ cr.byte_hi }} ; SET LR10 {{ cr.byte_lo }} ;;
    SET LR11 {{ cr.byte_hi }} ;;
    SET LR15 {{ cr.remm1 }} ;;
    INC LR15 1 ;;
    ADDB LRD10 LR15 ;;
    SET LR14 LR15 ;;
    SET LR15 CR0 ;;
    INC LR15 121 ;;
    DEC LR15 8 ;;
{{ name }}_top:
    BLT.S LR14 LR15 {{ name }}_norm ;;
    B {{ name }}_tailsetup ;;
{{ name }}_norm:
    MULT.RC.VE LR2 LR1 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; INC LR14 8 ; BLT.S LR14 LR15 {{ name }}_norm ;;
{{ name }}_tailsetup:
    ADDBI LRD8 -7 ; ADDBI LRD10 -7 ;;
    SET LR15 CR0 ;;
    INC LR15 127 ;;
    BLT.S LR14 LR1 {{ name }}_tail ;;
    B {{ name }}_done ;;
{{ name }}_tail:
    MULT.RC.VE LR2 LR1 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR14 1 ; BLT.S LR14 LR15 {{ name }}_tail ;;
{{ name }}_done:
{% endmacro %}
{% macro segA(name, shifted=false) %}
    SET LR8 {{ cr.byte_lo }} ; SET LR9 {{ cr.byte_hi }} ; SET LR10 {{ cr.byte_lo }} ;;
    SET LR11 {{ cr.byte_hi }} ;;
    {% if shifted %}
    SET LR15 {{ cr.remm1 }} ;;
    INC LR15 1 ;;
    SUB LR15 LR1 LR15 ;;
    ADDB LRD8 LR15 ;;
    {% endif %}
    SET LR14 CR0 ;;
    SET LR15 {{ cr.remm1 }} ;;
    DEC LR15 6 ;;
    DEC LR15 8 ;;
{{ name }}_top:
    BLT.S LR14 LR15 {{ name }}_norm ;;
    B {{ name }}_tailsetup ;;
{{ name }}_norm:
    MULT.RC.VE LR1 LR1 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.RESHAPE LRD8 LRD10 0 ;;
    ADDBI LRD8 8 ; ADDBI LRD10 8 ; INC LR14 8 ; BLT.S LR14 LR15 {{ name }}_norm ;;
{{ name }}_tailsetup:
    ADDBI LRD8 -7 ; ADDBI LRD10 -7 ;;
    SET LR15 {{ cr.remm1 }} ;;
    INC LR15 1 ;;
    BLT.S LR14 LR15 {{ name }}_tail ;;
    B {{ name }}_done ;;
{{ name }}_tail:
    MULT.RC.VE LR1 LR1 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.RESHAPE LRD8 LRD10 7 ;;
    ADDBI LRD8 1 ; ADDBI LRD10 1 ; INC LR14 1 ; BLT.S LR14 {{ cr.remm1 }} {{ name }}_tail ;;
{{ name }}_done:
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ;;
    INC LR1 128 ;;
    {{ loadlut(cr.lut_exp2) }}
    MULT.VE LR0 CR0 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE exp2 {{ dsfull }} {{ qfi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R0 LR0 {{ cr.scalar }} ;;
    {% for i in range(8) %}
    MULT.VE LR0 CR1 0 LR0 {{ dsfull }} {{ qfi }} ; ACC.{{ 'ADD.FIRST' if i == 0 else 'ADD' }} ;;
    {% endfor %}
    {{ loadlut(cr.lut_reciprocal) }}
    ACTIVATE.QUANTIZE reciprocal {{ dsfull }} {{ qfi }} {{ cr.scalar }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.scalar }} ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
plane:
    SET LR6 CR0 ;;
pair:
    SET LR7 CR0 ;;
oc_loop:
    SET LR14 {{ cr.remm1 }} ;;
    INC LR14 1 ;;
    BEQ LR14 CR0 rem0_dispatch ;;
    BLT.S LR7 {{ cr.full }} direct_dispatch ;;
    BEQ LR7 {{ cr.full }} straddle_check ;;
    B shifted_check ;;
rem0_dispatch:
    BLT.S LR7 {{ cr.full }} direct_dispatch ;;
    B second_check_rem0 ;;
second_check_rem0:
    ADD LR15 LR6 LR6 ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.d2 }} direct_dispatch ;;
    B zero_dispatch ;;
straddle_check:
    ADD LR15 LR6 LR6 ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.d2 }} do_straddle ;;
    B direct_dispatch ;;
shifted_check:
    ADD LR15 LR6 LR6 ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.d2 }} do_shifted ;;
    B zero_dispatch ;;
direct_dispatch:
    SET LR15 {{ cr.och }} ;;
    DEC LR15 1 ;;
    BEQ LR7 LR15 direct_last ;;
    B direct_full ;;
zero_dispatch:
    SET LR15 {{ cr.och }} ;;
    DEC LR15 1 ;;
    BEQ LR7 LR15 zero_last ;;
    B zero_full ;;
direct_full:
    {{ direct(dsfull) }}
direct_last:
    {{ direct(dslast) }}
zero_full:
    {{ zerochunk(dsfull) }}
zero_last:
    {{ zerochunk(dslast) }}
do_straddle:
    {{ gather_load() }}
    {{ segA('straddle_segA') }}
    {{ segB('straddle_segB') }}
    SET LR15 {{ cr.och }} ;;
    DEC LR15 1 ;;
    BEQ LR7 LR15 straddle_store_last ;;
    B straddle_store_full ;;
straddle_store_last:
    {{ gather_store(dslast) }}
straddle_store_full:
    {{ gather_store(dsfull) }}
do_shifted:
    {{ gather_load() }}
    {{ segA('shifted_segA', true) }}
    {{ segB('shifted_segB') }}
    SET LR15 {{ cr.och }} ;;
    DEC LR15 1 ;;
    BEQ LR7 LR15 shifted_store_last ;;
    B shifted_store_full ;;
shifted_store_last:
    {{ gather_store(dslast) }}
shifted_store_full:
    {{ gather_store(dsfull) }}
pair_done:
    SET LR14 {{ cr.remm1 }} ;;
    INC LR14 1 ;;
    BEQ LR14 CR0 next_pair ;;
    ADD LR15 LR6 LR6 ;;
    INC LR15 1 ;;
    BLT.S LR15 {{ cr.d2 }} pair_has_second ;;
    B next_pair ;;
pair_has_second:
    SET LR15 CR0 ;;
    INC LR15 64 ;;
    BLT.S LR14 LR15 pair_inc_in ;;
    BEQ LR14 LR15 pair_inc_in ;;
    B next_pair ;;
pair_inc_in:
    INC LR3 1 ;;
next_pair:
    INC LR6 1 ;;
    BLT.S LR6 LR13 pair ;;
    INC LR5 1 ;;
    BLT.S LR5 LR12 plane ;;
    HALT ;;
