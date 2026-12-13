{% set full = cr.full_one ~ '.L' %}
{% set one = cr.full_one ~ '.H' %}
{% set qi = cr.fmt0 ~ '.L' %}
{% set qo = cr.fmt0 ~ '.H' %}
{% set k1 = in1_d1 * in1_d3 %}
{% set k2 = in2_d1 * in2_d3 %}
{% set a0 = act_out0 | default('identity') %}
{% set a1 = act_out1 | default('identity') %}
{% set a2 = act_out2 | default('identity') %}
{% macro literal(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value %}
    INC {{ reg }} {{ value // 256**((value.bit_length()-1)//8) }} ;;
{% endif %}
{% for j in range((value.bit_length()-1)//8 - 1, -1, -1) %}
{% for p in range(8) %}
    ADD {{ reg }} {{ reg }} {{ reg }} ;;
{% endfor %}
{% if value // 256**j % 256 %}
    INC {{ reg }} {{ value // 256**j % 256 }} ;;
{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(more) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR3 1{% if more %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BLT.S LR3 LR8 gemm_lane{% endif %}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR15 CR0 ;;
    DEC LR15 1 ;;
    SET LR5 LR15 ; SET LR1 LR15 ;;
{{ literal('LR10', (n+127)//128) }}
{{ literal('LR14', (k-1)%128) }}
{{ literal('LR12', (k+127)//128) }}
{{ literal('LR13', 125) }}
gemm_row:
    SET LR4 LR15 ; SET LR6 CR0 ;;
gemm_tile:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR2 LR1 ; SET LR7 LR12 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR11 CR1 ;;
gemm_pass:
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ;;
gemm_chunk:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR3 LR15 ; SET LR8 LR13 ; BEQ LR7 CR1 gemm_final ;;
    B gemm_lane ;;
gemm_final:
    SET LR8 LR14 ; BLT.S LR14 CR1 gemm_last ;;
    DEC LR8 2 ;;
gemm_lane:
    {{ mac(true) }} ;;
gemm_last:
    {{ mac(false) }} ; DEC LR7 1 ; BEQ LR7 CR1 gemm_pass_end ;;
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; B gemm_chunk ;;
gemm_pass_end:
    BEQ LR11 CR0 gemm_store ;;
    SET LR11 CR0 ; SET LR2 LR1 ; SET LR7 LR12 ; B gemm_pass ;;
gemm_store:
{% if n % 128 %}
    INC LR6 1 ;;
    BEQ LR6 LR10 gemm_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ a0 }} {{ full }} {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1{% if not n % 128 %} ; INC LR6 1{% endif %} ;;
    B gemm_residual ;;
{% if n % 128 %}
gemm_tail:
    ACTIVATE.QUANTIZE {{ a0 }} {{ cr.tails }}.L {{ qo }} {{ cr.out0 }} LR5 ; INC LR5 1 ;;
{% endif %}
gemm_residual:
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qo }} ; ACC.SUB ; ACTIVATE.QUANTIZE identity {{ full }} {{ qo }} {{ cr.residual }} LR5 ; BLT.S LR6 LR10 gemm_tile ;;
gemm_next:
    SET LR1 LR2 ; DEC LR9 1 ; BNE LR9 CR1 gemm_row ;;

{# Cache rows shared with the consumer are written directly, in layout order. #}
{% macro copy_row(fmt, act, dest, ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ fmt }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ fmt }}.H {{ dest }} LR2
{%- endmacro %}
{% macro append(lane) %}
    MULT.EE LR5 CR1 0 LR0 {{ full }} {{ qo }} ; AGG.SUM.FIRST {{ lane }} {{ one }} ; LD.MULT R0 LR4 {{ cr.residual }} ; SET LR1 LR5 ;;
    MULT.EE LR1 CR1 0 LR0 {{ full }} {{ qo }} ; AGG.SUM {{ lane }} {{ one }} ; DEC LR1 128
{%- endmacro %}
{% macro begin_cache(offset, groups) %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    DEC LR2 1 ;;
{{ literal('LR4', offset//128) }}
    DEC LR4 1 ;;
{{ literal('LR5', 128+offset%128) }}
{{ literal('LR7', groups) }}
{{ literal('LR9', 255) }}
    LD.MULT R1 LR4 {{ cr.out0 }} ; INC LR4 1 ;;
{% endmacro %}
{% macro advance(label) %}
    INC LR5 1 ; BNE LR5 LR9 {{ label }} ;;
    SET LR5 CR0 ; LD.MULT R1 LR4 {{ cr.out0 }} ; INC LR4 1 ;;
    INC LR5 128 ; B {{ label }} ;;
{% endmacro %}
{{ begin_cache(n-k1-k2, in1_d0*k1) }}
{{ literal('LR10', in1_d1*((in1_d3+127)//128)) }}
{{ literal('LR11', in1_d2//128) }}
{{ literal('LR12', 125) }}
{{ literal('LR13', (in1_d3-1)%128) }}
    SET LR15 CR0 ; SET LR8 CR0 ;;
{% macro key_lane() %}
    MULT.EE LR8 CR1 0 LR0 {{ full }} {{ cr.fmt1 }}.L ; AGG.SUM.FIRST LR6 {{ one }} ; INC LR6 1
{%- endmacro %}
{% macro key_load() %}
    LD.MULT R0 LR1 {{ cr.in1 }} ; ADD LR1 LR1 LR10
{%- endmacro %}
cache_key:
    SUB LR1 LR15 LR10 ; SET LR14 LR11 ;;
{% if in1_d2 // 128 %}
key_chunk:
    SET LR6 CR0 ; {{ key_load() }} ;;
    DEC LR6 1 ;;
key_tokens:
    {{ key_lane() }} ; {{ key_load() }} ; BLT.S LR6 LR12 key_tokens ;;
    {{ key_lane() }} ; ACTIVATE.QUANTIZE {{ a1 }} {{ full }} {{ cr.fmt1 }}.H {{ cr.out1 }} LR2 ; INC LR2 1 ; DEC LR14 1 ; BNE LR14 CR1 key_chunk ;;
{% endif %}
{% set tail = in1_d2%128 %}
{% if tail %}
    SET LR6 CR0 ; {{ key_load() }} ;;
    DEC LR6 1 ;;
{% if tail > 1 %}
{{ literal('LR14', tail-1) }}
    DEC LR14 1 ;;
    DEC LR14 1 ;;
key_tail:
    {{ key_lane() }} ; {{ key_load() }} ; BLT.S LR6 LR14 key_tail ;;
{% endif %}
    {{ key_lane() }} ;;
{% else %}
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% endif %}
    INC LR6 1 ;;
    {{ append('LR6') }} ; ACTIVATE.QUANTIZE {{ a1 }} {{ cr.tails }}.H {{ cr.fmt1 }}.H {{ cr.out1 }} LR2 ; INC LR2 1 ;;
    MULT.VE LR0 CR0 0 LR0 {{ full }} {{ qo }} ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE relu {{ full }} {{ cr.fmt1 }}.H {{ cr.out1 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BEQ LR3 LR7 keys_done ;;
    BEQ LR8 LR13 key_head ;;
    INC LR8 1 ; B key_advance ;;
key_head:
    SET LR8 CR0 ; INC LR15 {{ (in1_d3+127)//128 }} ;;
key_advance:
{{ advance('cache_key') }}
keys_done:
{% set packed = in2_d3 == 64 %}
{% set paired = packed and in2_d2 % 2 %}
{% set copies = in2_d2 // (2 if packed else 1) %}
{{ begin_cache(n-k2, in2_d0*in2_d1) }}
{{ literal('LR10', copies) }}
{{ literal('LR11', (64 if paired else 0) + in2_d3-1) }}
{{ literal('LR12', in2_d1) }}
{{ literal('LR13', 2) }}
    SET LR15 CR0 ;;
cache_value:
    SET LR8 LR10 ; SUB LR1 LR15 LR12 ;;
{% if copies %}
value_copy:
    LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR1 LR1 LR12 ;;
{% if packed %}
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.fmt2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR1 LR1 LR12 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.fmt2 }}.L ; ACC.STRIDE 64 off on LR13 ; ACTIVATE.QUANTIZE {{ a2 }} {{ full }} {{ cr.fmt2 }}.H {{ cr.out2 }} LR2 ; INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 value_copy ;;
{% else %}
    {{ copy_row(cr.fmt2, a2, cr.out2, cr.value_ds ~ '.H') }} ; INC LR2 1 ; DEC LR8 1 ; BNE LR8 CR1 value_copy ;;
{% endif %}
{% endif %}
    SET LR6 CR0{% if paired %} ; LD.MULT R0 LR1 {{ cr.in2 }} ; ADD LR1 LR1 LR12 ;;
    INC LR6 64 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ cr.fmt2 }}.L ; ACC.ADD.FIRST ; INC LR1 1{% endif %} ;;
value_lane:
    {{ append('LR6') }} ; BEQ LR6 LR11 value_store ;;
    INC LR6 1 ;;
{{ advance('value_lane') }}
value_store:
    ACTIVATE.QUANTIZE {{ a2 }} {{ cr.value_ds }}.{{ 'H' if paired else 'L' }} {{ cr.fmt2 }}.H {{ cr.out2 }} LR2 ; INC LR2 1 ; INC LR3 1 ;;
    BEQ LR3 LR7 finished ;;
    INC LR15 1 ;;
{{ advance('cache_value') }}
finished:
    HALT ;;
