{% macro product(slot, ra) %}
    MULT.RC.VV {{ slot }} {{ ra }} 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L
{%- endmacro %}
{% macro load_input(ra) %}
    LD.MULT {{ ra }} LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR8 1
{%- endmacro %}
{% macro load_weight(slot) %}
    LD.MULT.CYCLIC LR4 {{ cr.w }} {{ slot }} ; INC LR4 1
{%- endmacro %}
{% macro store(ds) %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ;;
{% endmacro %}
{% macro number(reg, value) %}
    SET {{ reg }} CR0 ;;
{% if value <= 255 %}
{% if value %}    INC {{ reg }} {{ value }} ;;{% endif %}
{% else %}
{% for bit in range(value.bit_length() - 1, -1, -1) %}
{% if not loop.first %}    ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{ reg }} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    INC LR1 128 ; SET LR7 CR0 ;;
    {{ number('LR9', out0_d0) }}
    DEC LR7 1 ;;
batch:
    SET LR10 CR0 ; SET LR11 {{ cr.out0_d2 }} ; SET LR14 CR0 ;;
    DEC LR10 1 ;;
feature:
    SET LR12 LR5 ;;
    {{ number('LR13', out0_d1) }}
tile:
{% if bias %}
    SET LR6 LR14 ; SET LR2 CR0 ; LD.MULT R1 LR14 {{ cr.b }} ;;
{% for p in range(2) %}
    MULT.VE {{ 'LR0' if p % 2 else 'LR1' }} CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if p == 0 %}.FIRST ; LD.MULT R0 LR6 {{ cr.b }} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% else %}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 CR0 ;;
{% endif %}
position:
    SUB LR3 LR12 CR1 ; SET LR4 LR10 ; SET LR8 {{ cr.chunks }} ;;
    {{ load_input('R0') }} ;;
{% for i in range(2) %}
chunk{{ i }}:
    {{ load_weight('LR0') }} ;;
    {{ product('LR0', 'R' ~ i) }} ; {{ load_weight('LR1') }} ; BEQ LR8 CR0 last_chunk{{ i }} ;;
    {{ product('LR1', 'R' ~ i) }} ; {{ load_input('R' ~ (1-i)) }}{% if i %} ; B chunk0{% endif %} ;;
{% endfor %}
{% for i in range(2) %}
last_chunk{{ i }}:
    {{ product('LR1', 'R' ~ i) }}{% if not i %} ; B finish_position{% endif %} ;;
{% endfor %}
finish_position:
    ADD LR12 LR12 {{ cr.chunks }} ; DEC LR13 1 ; INC LR2 1 ;;
    BEQ LR13 CR0 last_tile ;;
    BLT.S LR2 LR1 position ;;
    {{ store(cr.full) }}
    B tile ;;
last_tile:
    {{ store(cr.tail) }}
    ADD LR10 LR10 {{ cr.wstep }} ; DEC LR11 1 ; INC LR14 2 ;;
    BNE LR11 CR0 feature ;;
    SET LR5 LR12 ; DEC LR9 1 ;;
    BNE LR9 CR0 batch ;;
    SET LR0 CR0 ; SET LR6 CR0 ; DEC LR15 1 ;;
    SET LR2 CR0 ;;
    INC LR2 2 ;;
{% for channel in range(in1_d1) %}
    {{ number('LR10', out1_d1 // in1_d1) }}
    SET LR11 LR15 ;;
copy_repeat_{{ channel }}:
    SET LR2 CR0 ;;
    INC LR2 2 ;;
{% set bounds = [0, in1_d2 // 2, (in1_d2 - channel + 2 * in1_d1 - 1) // (2 * in1_d1), (in1_d2 - channel - in1_d1 + 2 * in1_d1 - 1) // (2 * in1_d1), (2 * in1_d2 - channel + 2 * in1_d1 - 1) // (2 * in1_d1), (2 * in1_d2 - channel - in1_d1 + 2 * in1_d1 - 1) // (2 * in1_d1)] | sort %}
{% for s in range(bounds | length - 1) %}
{% set start = bounds[s] %}
{% set end = bounds[s+1] %}
{% if end > start and start >= 0 and end <= in1_d2 // 2 %}
{% set a = 2 * in1_d1 * start + channel %}
{% set b = a + in1_d1 %}
    {{ number('LR3', (a // in1_d2) * ((in1_d2 + 1) // 2) + (a % in1_d2) // 2) }}
    {{ number('LR4', (b // in1_d2) * ((in1_d2 + 1) // 2) + (b % in1_d2) // 2) }}
    {{ number('LR5', end - start) }}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
copy_prefix_{{ channel }}_{{ s }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off {{ 'on_inv' if (a % in1_d2) % 2 else 'on' }} LR0 ; LD.MULT R0 LR4 {{ cr.in1 }} ; INC LR3 {{ in1_d1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off {{ 'on_inv' if (b % in1_d2) % 2 else 'on' }} LR2 ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR4 {{ in1_d1 }} ; DEC LR5 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1 ; BNE LR5 CR0 copy_prefix_{{ channel }}_{{ s }} ;;
{% endif %}
{% endfor %}
{% set a = (in1_d2 - 1) * in1_d1 + channel %}
    {{ number('LR3', (a // in1_d2) * ((in1_d2 + 1) // 2) + (a % in1_d2) // 2) }}
    LD.MULT R0 LR3 {{ cr.in1 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off {{ 'on_inv' if (a % in1_d2) % 2 else 'on' }} LR0 ; SET LR7 LR6 ;;
    SET LR2 CR0 ;;
    INC LR2 64 ;;
copy_new_{{ channel }}:
    LD.MULT R0 LR7 {{ cr.out0 }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR2 {{ cr.tail }}.L ; INC LR7 1 ;;
    INC LR2 1 ;;
    BLT.S LR2 LR1 copy_new_{{ channel }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1 ; DEC LR10 1 ;;
    BEQ LR10 CR0 copy_done_{{ channel }} ;;
copy_again_{{ channel }}:
    SET LR3 LR11 ;;
    {{ number('LR5', (out1_d2 + 1) // 2) }}
    LD.MULT R0 LR3 CR0 ; INC LR3 1 ;;
copy_row_{{ channel }}:
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out1 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 CR0 ; INC LR3 1 ; DEC LR5 1 ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1 ; BNE LR5 CR0 copy_row_{{ channel }} ;;
    DEC LR10 1 ;;
    BNE LR10 CR0 copy_again_{{ channel }} ;;
copy_done_{{ channel }}:
    INC LR6 64 ;;
{% endfor %}
    HALT ;;
