{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if 0 < value <= 255 %}
    INC {{ reg }} {{ value }} ;;
{% elif value > 255 %}
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% set f = cr.full ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% macro product(slot, ra) %}MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR2 {{ f }}{% endmacro %}
{% macro dot_tile(label, count, ds) %}
    {{ number('LR11', count - 1) }}
    SET LR2 CR0 ; SET LR8 CR0 ;;
{% if bias %}
    LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
{% endif %}
{{ label }}_feature:
    SUB LR3 LR5 CR1 ;;
    {{ number('LR8', (k + 127) // 128 - 1) }}
    LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
{{ label }}_chunk:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ product('LR0','R0') }} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; BEQ LR8 CR0 {{ label }}_last ;;
    {{ product('LR0','R0') }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1 ; B {{ label }}_chunk ;;
{{ label }}_last:
    {{ product('LR0','R0') }} ;;
    INC LR2 1 ; BLT.S LR2 LR11 {{ label }}_feature ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    {{ number('LR9', m) }}
gemm_row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ; DEC LR6 1 ;;
{% if n // 128 %}
    {{ number('LR10', n // 128) }}
gemm_tile:
    {{ dot_tile('full', 128, f) }}
    DEC LR10 1 ; BNE LR10 CR1 gemm_tile ;;
{% endif %}
{% if n % 128 %}
    {{ dot_tile('tail', n % 128, cr.tail ~ '.L') }}
{% endif %}
    {{ number('LR3', (k + 127) // 128) }}
    ADD LR5 LR5 LR3 ; DEC LR9 1 ; BNE LR9 CR1 gemm_row ;;

{# Gather from the recorded view's token-major backing storage. The
   token stride crosses stored dimension boundaries, so changing only
   the stored lane axis cannot make a viewed token vector contiguous. #}
    {{ number('LR9', in1_d0 * in1_d1 * in1_d3) }}
    {{ number('LR11', in1_d1 * ((in1_d3 + 127) // 128)) }}
    {{ number('LR12', ([128, in1_d3] | min) - 1) }}
    {{ number('LR7', 2 * ((n // 3) // 128)) }}
    {{ number('LR6', (n // 3) % 128) }}
    {{ number('LR10', (n // 3) * 2 * ((k + 127) // 128)) }}
    DEC LR10 1 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR14 1 ;;
key_feature:
    SUB LR5 LR3 LR11 ;;
{% macro key_row(label, count, append, ds) %}
{% if count %}
    {{ number('LR8', [0, count - 3] | max) }}
{% if count == 2 %}    DEC LR8 1 ;;{% endif %}
    SET LR2 CR0 ; LD.MULT R0 LR5 {{ cr.in1 }} ; ADD LR5 LR5 LR11 ;;
    DEC LR2 1 ;;
{% if count > 1 %}
{{ label }}_token:
    MULT.EE LR4 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R0 LR5 {{ cr.in1 }} ; ADD LR5 LR5 LR11 ; INC LR2 1 ; BLT.S LR2 LR8 {{ label }}_token ;;
{% endif %}
    MULT.EE LR4 CR1 0 LR0 {{ f }} {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
{% else %}
    SET LR2 CR0 ;;
    DEC LR2 1 ;;
{% endif %}
{% if append %}
{% if bias %}
    LD.MULT R0 LR7 {{ cr.b }} ; INC LR2 1 ;;
    SET LR5 LR7 ;;
    INC LR5 1 ;;
    MULT.EE LR6 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; LD.MULT R0 LR5 {{ cr.b }} ;;
    MULT.EE LR6 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR2 {{ cr.one }}.L ;;
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM.FIRST LR2 {{ cr.one }}.L ; INC LR2 1 ;;
{% endif %}
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
    {{ number('LR8', (k + 127) // 128) }}
key_dot:
    LD.MULT R0 LR5 {{ cr.in0 }} ; INC LR5 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ; INC LR10 1 ;;
    {{ product('LR0','R0') }} ; LD.MULT.CYCLIC LR10 {{ cr.w }} LR0 ; INC LR10 1 ;;
    {{ product('LR0','R0') }} ; DEC LR8 1 ; BNE LR8 CR1 key_dot ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ ds }} {{ cr.qf_out1 }}.L CR0 LR14 ; INC LR14 1 ;;
{% endmacro %}
{% if in1_d2 // 128 %}
    {{ number('LR1', in1_d2 // 128) }}
key_block:
    {{ key_row('key_full', 128, false, f) }}
    DEC LR1 1 ; BNE LR1 CR1 key_block ;;
{% endif %}
    {{ key_row('key_append', in1_d2 % 128, true, cr.one ~ '.H') }}
    {{ number('LR8', 127) }}
    INC LR6 1 ; BLT.S LR6 LR8 key_next ;;
    SET LR6 CR0 ; INC LR7 2 ;;
key_next:
    INC LR4 1 ; BLT.S LR4 LR12 key_continue ;;
    SET LR4 CR0 ; INC LR3 1 ;;
key_continue:
    DEC LR9 1 ; BNE LR9 CR1 key_feature ;;

{# Pack two value tokens into each output row, taking the second half
   from the GEMM projection on the last pair. #}
    {{ number('LR7', (2 * (n // 3)) // 128) }}
    {{ number('LR6', ((2 * (n // 3)) % 128) // 64) }}
    {{ number('LR9', in2_d0 * in2_d1) }}
    {{ number('LR11', in2_d1) }}
    SET LR3 LR13 ; SET LR1 CR0 ; DEC LR15 1 ;;
    INC LR1 2 ;;
value_head:
    SUB LR4 LR3 LR11 ;;
{% if in2_d2 // 2 %}
    {{ number('LR10', in2_d2 // 2) }}
    LD.MULT R0 LR4 CR0 ; ADD LR4 LR4 LR11 ;;
value_pair:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR4 CR0 ; ADD LR4 LR4 LR11 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR1 ; LD.MULT R0 LR4 CR0 ; ADD LR4 LR4 LR11 ; ACTIVATE.QUANTIZE {{ act_out2 | default('identity') }} {{ f }} {{ cr.qf_out2 }}.L CR0 LR15 ; INC LR15 1 ; DEC LR10 1 ; BNE LR10 CR1 value_pair ;;
{% else %}
    LD.MULT R0 LR4 CR0 ; ADD LR4 LR4 LR11 ;;
{% endif %}
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_in2 }}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT R0 LR7 {{ cr.out0 }} ; BEQ LR6 CR0 value_low ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on_inv LR1 ; SET LR6 CR0 ; INC LR7 1 ; B value_store ;;
value_low:
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ cr.qf_out0 }}.L ; ACC.STRIDE 64 off on LR1 ; INC LR6 1 ;;
value_store:
    ACTIVATE.QUANTIZE {{ act_out2 | default('identity') }} {{ f }} {{ cr.qf_out2 }}.L CR0 LR15 ; INC LR15 1 ; INC LR3 1 ; DEC LR9 1 ; BNE LR9 CR1 value_head ;;
    HALT ;;
