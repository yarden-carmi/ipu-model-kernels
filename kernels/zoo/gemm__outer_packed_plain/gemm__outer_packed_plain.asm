{% if not bias and in0_d0 == 1 and in0_d1 <= 64 and k % 2 == 0 and k >= 4 and n % 128 == 0 and out0_d3 == 64 and out0_d2 % 2 == 0 %}
{% macro imm(reg, value) %}
    SET {{ reg }} CR0 ;;
    {% for bit in range(value.bit_length() - 1, -1, -1) %}
    {% if not loop.first %}ADD {{ reg }} {{ reg }} {{ reg }} ;;{% endif %}
    {% if (value // 2**bit) % 2 %}INC {{ reg }} 1 ;;{% endif %}
    {% endfor %}
{% endmacro %}
{% macro pair(next_input) %}
    MULT.RC.VE LR0 LR2 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD{% if next_input %} ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ; DEC LR5 1 ; BNE LR5 CR1 k_loop{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
    {{ imm('LR6', in0_d1) }}
row_loop:
    SET LR4 CR0 ; SET LR11 LR2 ;;
    INC LR11 {{ in0_d1 }} ; DEC LR4 1 ;;
    {{ imm('LR8', n // 128) }}
tile_loop:
    SET LR3 CR0 ;;
    DEC LR3 1 ;;
    {{ imm('LR5', k // 2 - 1) }}
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{ cr.in0 }} ; INC LR3 1 ;;
k_loop:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ pair(true) }}
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    {{ pair(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR8 1 ; BNE LR8 CR1 tile_loop ;;
    INC LR2 1 ; DEC LR6 1 ; BNE LR6 CR1 row_loop ;;
    HALT ;;
{% else %}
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
{% set chunks = (k + 127) // 128 %}
{% if not bias and in0_d0 == 1 and in0_d1 == 1 and out0_d0 == 1 and out0_d1 == 1 and chunks <= 32 %}
    {# Keep the first three K rows resident; stream the rest through slot 3. #}
{% set slots = ['LR0', 'LR1', 'LR8', 'LR9'] %}
    ADD LR8 LR1 LR1 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    ADD LR9 LR8 LR1 ; SET LR4 CR0 ; SET LR11 {{ cr.out0_d2 }} ;;
    DEC LR4 1 ; DEC LR7 1 ; SET LR12 CR0 ;;
    INC LR12 3 ;;
{% for i in range([chunks, 3] | min) %}
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} {{ slots[i] }}{% if not loop.first %} ; INC LR3 1{% endif %} ;;
{% endfor %}
single_feature:
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% for i in range(chunks) %}
{% set slot = slots[[i, 3] | min] %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM{% if loop.first %}.FIRST{% endif %} LR0 {{ cr.full }}.L ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% if loop.last %} ; DEC LR11 1{% endif %} ;;
    {{ product(slot, 'R0') }}{% if loop.last %} ; {{ store(cr.tail) | trim | replace(';;', '') }} ; BNE LR11 CR0 single_feature{% elif i + 1 < 3 %} ; LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1{% else %} ; LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR9{% if i == 2 %} ; SET LR3 LR12{% else %} ; INC LR3 1{% endif %}{% endif %} ;;
{% if not loop.last and i + 1 >= 3 %}
    LD.MULT R0 LR4 {{ cr.w }} ; INC LR4 1 ;;
{% endif %}
{% endfor %}
{% else %}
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
{% endif %}
    SET LR0 CR0 ; SET LR6 CR0 ; DEC LR15 1 ;;
    SET LR2 CR0 ;;
    INC LR2 2 ;;
{% for channel in range(0) %}
{% set repeats = out1_d1 // in1_d1 %}
{% set triple = repeats == 3 %}
{% if triple %}
    {# Fan out each assembled cache row while it is still in R_ACC. #}
    {{ number('LR10', (out1_d2 + 1) // 2) }}
    ADD LR8 LR15 LR10 ;;
    ADD LR9 LR8 LR10 ;;
{% else %}
    {{ number('LR10', repeats) }}
copy_repeat_{{ channel }}:
{% endif %}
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
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; ACC.STRIDE 64 off {{ 'on_inv' if (b % in1_d2) % 2 else 'on' }} LR2 ; LD.MULT R0 LR3 {{ cr.in1 }} ; INC LR4 {{ in1_d1 }} ; DEC LR5 1{% if triple %} ; ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1{% endif %} ;;
{% if triple %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR8 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR9 ; INC LR9 1 ; BNE LR5 CR0 copy_prefix_{{ channel }}_{{ s }} ;;
{% else %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1 ; BNE LR5 CR0 copy_prefix_{{ channel }}_{{ s }} ;;
{% endif %}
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
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR15 ; INC LR15 1{% if not triple %} ; DEC LR10 1{% endif %} ;;
{% if triple %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR8 ; INC LR8 1 ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L CR0 LR9 ; INC LR9 1 ;;
    SET LR15 LR9 ;;
{% else %}
    BNE LR10 CR0 copy_repeat_{{ channel }} ;;
{% endif %}
    INC LR6 64 ;;
{% endfor %}
    HALT ;;
{% endif %}
