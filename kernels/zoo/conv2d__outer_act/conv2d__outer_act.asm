{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set pack = 1 %}
{% set ob = (out0_d1 + 127) // 128 %}
{% if groups == 1 and cin <= 128 and cout <= 128 and kh == 3 and kw == 3 %}
{% macro offset(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR10', -padding * in0_d3 - padding) }}
dense_y:
    SET LR3 CR0 ; SET LR11 LR10 ; SET LR1 LR12 ;;
dense_x:
    SET LR5 CR0 ; SET LR9 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
dense_channel:
{% for ky in range(3) %}
{% for kx in range(3) %}
    SET LR7 LR2 ; SET LR8 LR3 ;;
    {{ offset('LR7', ky - padding) }}
    {{ offset('LR8', kx - padding) }}
    BLT.S LR7 CR0 dense_skip_{{ky}}_{{kx}} ; SET LR6 LR11 ;;
    BGE.S LR7 {{ cr.bounds }}.L dense_skip_{{ky}}_{{kx}} ;;
    BLT.S LR8 CR0 dense_skip_{{ky}}_{{kx}} ;;
    BGE.S LR8 {{ cr.bounds }}.H dense_skip_{{ky}}_{{kx}} ;;
    {{ offset('LR6', ky * in0_d3 + kx) }}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR9 {{ full }} ; INC LR5 1 ; B dense_next_{{ky}}_{{kx}} ;;
dense_skip_{{ky}}_{{kx}}:
    INC LR5 2 ;;
dense_next_{{ky}}_{{kx}}:
{% endfor %}
{% endfor %}
    INC LR9 1 ; BLT.S LR9 {{ cr.interior_end }}.H dense_channel ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    {{ offset('LR1', out0_d2) }}
    INC LR11 {{ stride }} ; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L dense_x ;;
    {{ offset('LR10', stride * in0_d3) }}
    INC LR12 1 ; INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H dense_y ;;
    HALT ;;
{% elif cin == groups == cout and cin <= 128 and kh == 3 and kw == 3 %}
{% macro offset(reg, n) %}
{% for i in range(0, n | abs, 255) %}
    {{ 'INC' if n > 0 else 'DEC' }} {{ reg }} {{ [255, (n | abs) - i] | min }} ;;
{% endfor %}
{% endmacro %}
{% if padding == 1 and in0_d3 >= 3 and in0_d2 >= 3 and (stride == 1 or (in0_d3 % 2 == 0 and in0_d2 % 2 == 0)) %}
{# Keep the bias in cyclic slot zero, and stream each input and its two
   coefficient digits through the other slot and R0. Walk the contiguous
   output dimension, specializing boundary strips to avoid per-tap checks. #}
{% macro dw_pixel(ylo, yhi, xlo, xhi) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; SET LR6 LR10 ; SET LR7 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {{ offset('LR6', ylo * in0_d3 + xlo) }}
    INC LR7 {{ 2 + 2 * (3 * ylo + xlo) }} ;;
{% for ky in range(ylo, yhi) %}
{% for kx in range(xlo, xhi) %}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR4 ;;
    LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR7 1 ; LD.MULT R0 LR7 {{ cr.weights }} ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD{% if not (ky == yhi - 1 and loop.last) %} ; INC LR7 {{ 1 if not loop.last else 2 * (3 + xlo - kx) - 1 }}{% endif %}{% if not loop.last %} ; INC LR6 1{% endif %} ;;
{% endfor %}
{% if ky + 1 < yhi %}
    {{ offset('LR6', in0_d3 + xlo - (xhi - 1)) }}
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    {{ offset('LR10', stride * in0_d3) }}
{% endmacro %}
{% macro dw_column(tag, xlo, xhi) %}
    SET LR10 LR11 ; SET LR2 CR0 ;;
    {{ dw_pixel(1, 3, xlo, xhi) }}
    INC LR2 {{ stride }} ;;
dw_rows_{{ tag }}:
    {{ dw_pixel(0, 3, xlo, xhi) }}
{% if stride == 2 %}
    INC LR2 2 ;;
    BLT.S LR2 {{ cr.bounds }}.L dw_rows_{{ tag }} ;;
{% else %}
    INC LR2 1 ;;
    BLT.S LR2 {{ cr.output_ends }}.H dw_rows_{{ tag }} ;;
    {{ dw_pixel(0, 2, xlo, xhi) }}
{% endif %}
    INC LR11 {{ stride }} ; INC LR3 {{ stride }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR1 CR0 ;;
    SET LR3 CR0 ; SET LR11 CR0 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    INC LR4 128 ; DEC LR1 1 ; SET LR5 CR1 ;;
    {{ offset('LR11', -in0_d3 - 1) }}
    {{ dw_column('left', 1, 3) }}
dw_columns:
    {{ dw_column('middle', 0, 3) }}
{% if stride == 2 %}
    BLT.S LR3 {{ cr.bounds }}.H dw_columns ;;
{% else %}
    BLT.S LR3 {{ cr.output_ends }}.L dw_columns ;;
    {{ dw_column('right', 0, 2) }}
{% endif %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR12 CR0 ;;
    {{ offset('LR10', -padding * in0_d3 - padding) }}
dw_new_y:
    SET LR3 CR0 ; SET LR11 LR10 ; SET LR1 LR12 ;;
dw_new_x:
    SET LR5 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
{% for ky in range(3) %}
{% for kx in range(3) %}
    SET LR7 LR2 ; SET LR8 LR3 ;;
    {{ offset('LR7', ky - padding) }}
    {{ offset('LR8', kx - padding) }}
    BLT.S LR7 CR0 skip_new_{{ky}}_{{kx}} ;;
    BGE.S LR7 {{ cr.bounds }}.L skip_new_{{ky}}_{{kx}} ;;
    BLT.S LR8 CR0 skip_new_{{ky}}_{{kx}} ;;
    BGE.S LR8 {{ cr.bounds }}.H skip_new_{{ky}}_{{kx}} ;;
    SET LR6 LR11 ; SET LR5 CR0 ;;
    {{ offset('LR6', ky * in0_d3 + kx) }}
    {{ offset('LR5', 2 + 2 * (ky * 3 + kx)) }}
    LD.MULT.CYCLIC LR6 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT R0 LR5 {{ cr.weights }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
skip_new_{{ky}}_{{kx}}:
{% endfor %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    {{ offset('LR1', out0_d2) }}
    INC LR11 {{ stride }} ; INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L dw_new_x ;;
    {{ offset('LR10', stride * in0_d3) }}
    INC LR12 1 ; INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H dw_new_y ;;
    HALT ;;
{% endif %}
{% elif cin == groups and cin == cout and cin <= 128 and 65 <= in0_d2 <= 128 and in0_d2 % 2 == 0 and in0_d3 % 2 == 0 and kh == 3 and kw == 3 and padding == 1 and stride == 2 %}
{# Each pair of coefficient rows serves three input columns. #}
{% macro channel(tag, left, final) %}
    LD.MULT R0 LR5 {{ cr.weights }} ; INC LR5 1 ;;
{% for tap in range(1 if left else 0, 3) %}
{% set win = ['LR2', 'LR9', 'LR10'][tap] %}
    MULT.RC.VV {{ win }} R0 {{ tap + 1 }} LR3 {{ cr.full }}.H {{ qi }} ; AGG.SUM LR6 {{ full }} {% if loop.first %}; LD.MULT R1 LR5 {{ cr.weights }} ; INC LR5 1 ; INC LR6 1{% endif %} ;;
    MULT.RC.VV {{ win }} R1 {{ tap + 1 }} LR3 {{ cr.full }}.H {{ qi }} ; AGG.SUM LR6 {{ full }} {% if not (loop.last and final) %}; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 {% if loop.last %}; ADD LR7 LR7 {{ cr.dw_column_step }}.{{ 'H' if left else 'L' }} ; INC LR5 4 ; BLT.S LR6 {{ cr.interior_end }}.H dw_channel_{{ tag }}{% else %}; INC LR7 1{% endif %}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro pixel(tag, left=false) %}
    {# The previous store (or the prologue) loaded the high bias digit. #}
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.weights }} LR0 ; SET LR7 LR4 ; SET LR6 LR15 ; ADD LR5 LR12 CR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 2 ; LD.MULT.CYCLIC LR7 {{ cr.in0 }} LR0 ;;
{% if cin > 1 %}
dw_channel_{{ tag }}:
    {{ channel(tag, left, false) }}
{% endif %}
    {{ channel(tag, left, true) }}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ; INC LR1 1 ; INC LR4 {{ 1 if left else 2 }} {% if not left %}; BLT.S LR4 {{ cr.output_ends }}.L dw_x{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR15 CR0 ;;
    DEC LR1 1 ; SET LR3 CR1 ; SET LR11 CR0 ;;
    DEC LR15 1 ; SET LR5 CR0 ; SET LR10 CR0 ;;
    INC LR5 2 ; INC LR10 152 ;;
    BEQ LR10 {{ cr.qf_in0 }}.L dw_mask ;;
    INC LR5 1 ;;
dw_mask:
    LD.MASK LR5 {{ cr.weights }} ;;
    INC LR3 2 ; SET LR8 CR1 ; LD.MULT.CYCLIC LR0 {{ cr.weights }} LR0 ;;
    SET LR13 CR0 ; SET LR14 CR0 ;;
dw_y:
    SET LR10 CR0 ; SET LR12 CR0 ;;
{% for phase in range(7) %}
    BEQ LR13 LR10 dw_phase_{{ phase }} ; INC LR10 1 ;;
{% endfor %}
{% for phase in [7, 0, 1, 2, 3, 4, 5, 6] %}
dw_phase_{{ phase }}:
    SET LR2 LR11 ; {% if phase // 3 %}INC LR12 {{ 2 * (phase // 3) }} ; {% endif %} ;;
    {{ 'INC' if phase % 3 == 2 else 'DEC' }} LR2 {{ 1 if phase % 3 else 3 }} ; B dw_row ;;
{% endfor %}
dw_row:
    INC.MODP2 LR2 CR0 9 ; SET LR4 CR0 ;;
    SET LR9 LR2 ; SET LR10 LR2 ;;
    DEC LR9 32 ; DEC LR10 64 ;;
    {{ pixel('left', true) }}
{% if out0_d3 > 1 %}
dw_x:
    {{ pixel('interior') }}
{% endif %}
    SET LR3 CR0 ; INC.MODP2 LR13 CR1 3 ; INC LR14 2 ;;
    BGE.S LR14 {{ cr.bounds }}.L dw_end ;;
    BNE LR13 CR0 dw_y ;;
    INC LR11 16 ; B dw_y ;;
dw_end:
    HALT ;;
{% else %}
{# Valid unit-stride windows never leave the input. Track their packed
   row and lane directly rather than dividing the x coordinate per tap. #}
{% set rolling = pack > 1 and padding == 0 and stride == 1 %}
{% set fast32 = cin == 32 and cout == 32 and in0_d3 == 322 and in0_d2 == 32 and kh == 3 and kw == 3 and padding == 0 %}

{% macro advance_packed(tag, row, lane) %}
{% if not fast32 %}    INC {{ lane }} {{ in0_d2 }} ;;
{% endif %}
    BLT.S {{ lane }} {{ cr.interior_end }}.H phase_{{ tag }} ;;
    SET {{ lane }} CR0 ; INC {{ row }} 1 ;;
phase_{{ tag }}:
{% endmacro %}

{# Stream one output-channel vector of weights per word. Each R0 load
   supplies all the vertical samples for one input channel and x tap. #}
{% macro vertical(tag, first, end) %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior') %}
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ; ADD LR13 LR9 CR1 ;;
    LD.MULT R1 LR13 {{ cr.in0 }} ;;
    {% for ky in range(7) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if ci == 2 and loop.last %}; INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{ tag.replace('_interior', '') }}{% endif %} ;;
    {% endfor %}
    {% endfor %}
{% elif cin == 3 and kh == 7 and padding == 0 and in0_d2 <= 128 %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% for ci in range(3) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    {% endfor %}
    {% endfor %}
{% else %}
{% if not (cin == 3 and kh == 7 and in0_d2 > 128 and tag.endswith('_interior')) %}
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
{% if first %}
    INC LR14 {{ first }} ; INC LR5 {{ 2 * first }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% endif %}
ci_{{tag}}:
{% if ((cin == 64 and cout == 64 and in0_d3 == 162) or (cin == 32 and cout == 32 and in0_d3 == 322)) and kh == 3 and kw == 3 and padding == 0 %}
{% set nc = 32 if cin == 32 else 2 %}
{% for c in range(nc) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if c == nc - 1 and cin != 32 else 2 }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} {% if fast32 and c == nc - 1 and loop.last %}; INC LR6 32{% elif (c != nc - 1 or cin == 32) and loop.last %}; INC LR12 1{% if c == nc - 1 %} ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %}{% endif %} ;;
    {% if c == nc - 1 and cin != 32 %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
    {% endif %}
    {% endfor %}
{% endfor %}
{% else %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
{% if in0_d2 > 128 %}
    ADD LR13 LR9 CR1 ; LD.MULT R1 LR13 {{ cr.in0 }} ;;
{% endif %}
{% for ky in range(first, end) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.first %}; ADD LR9 LR9 {{ cr.stepc }}{% else %}; INC LR11 1{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 {{ 1 if not loop.last else 1 + 2 * (kh - end + first) }} ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if loop.last %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L ci_{{tag}}{% endif %} ;;
{% endfor %}
{% endif %}
{% if first %}
    DEC LR5 {{ 2 * first }} ;;
{% endif %}
{% endif %}
{% endmacro %}

{% macro generic_vertical(tag) %}
    SET LR9 LR4 ; SET LR12 CR0 ;;
generic_ci_{{tag}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR13 LR2 ; ADD LR11 LR6 LR2 ;;
{% if in0_d2 > 128 %}
    ADD LR14 LR9 CR1 ; LD.MULT R1 LR14 {{ cr.in0 }} ;;
{% endif %}
    ADD LR9 LR9 {{ cr.stepc }} ;;
{% for ky in range(kh) %}
    BLT.S LR13 CR0 omit_{{tag}}_{{ky}} ;;
    BGE.S LR13 {{ cr.bounds }}.L omit_{{tag}}_{{ky}} ;;
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; B next_y_{{tag}}_{{ky}} ;;
omit_{{tag}}_{{ky}}:
    INC LR5 1 ;;
next_y_{{tag}}_{{ky}}:
    INC LR5 1 {% if not loop.last %}; INC LR13 1 ; INC LR11 1{% else %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L generic_ci_{{tag}}{% endif %} ;;
{% endfor %}
{% endmacro %}

{% macro block(b) %}
    LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ; SET LR7 LR3 ; SET LR8 CR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ;;
{% if rolling %}
    SET LR4 LR10 ; SET LR6 LR15 ;;
{% endif %}
{% if false %}
    SET LR4 CR0 ; SET LR15 LR3 ;;
fast_split_{{b}}:
    BLT.S LR15 LR10 fast_slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B fast_split_{{b}} ;;
fast_slot_{{b}}:
    SET LR6 CR0 ;;
    {% for i in range(19) %}
    BEQ LR15 CR0 fast_start_{{b}} ;;
    INC LR6 6 ; DEC LR15 1 ;;
    {% endfor %}
    B x_tap_{{b}} ;;
fast_start_{{b}}:
    ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ;;
    {% for i in range(3) %}INC LR9 210 ;;{% endfor %}
    SET LR5 CR0 ;;
    {% for i in range(4) %}INC LR5 255 ;;{% endfor %}
    INC LR5 137 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
fast_ci_{{b}}:
    LD.MULT R0 LR9 {{ cr.in0 }} ; SET LR11 LR14 ;;
    {% for x in range(3) %}
    {% for y in range(3) %}
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 0 and y == 0 %}; SUB LR9 LR9 {{ cr.stepc }}{% elif y > 0 %}; INC LR11 1{% else %}; INC LR11 4{% endif %} ;;
    MULT.RC.VE LR0 LR11 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR5 1 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 {% if x == 2 and y == 2 %}; INC LR12 1 ; BLT.S LR12 {{ cr.channels }}.L fast_ci_{{b}}{% endif %} ;;
    {% endfor %}
    {% endfor %}
    B store_{{b}} ;;
{% endif %}
x_tap_{{b}}:
{% if rolling %}
{% elif pack == 1 %}
    BLT.S LR7 CR0 omit_x_{{b}} ; SET LR6 CR0 ; {{ 'ADD LR4 LR7 LR7' if in0_d2 > 128 else 'SET LR4 LR7' }} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
{% else %}
    BLT.S LR7 CR0 omit_x_{{b}} ;;
    BGE.S LR7 {{ cr.bounds }}.H omit_x_{{b}} ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR15 LR7 ;;
{% if pack == 4 and in0_d3 == 322 %}
{% for n in [64, 32, 16, 8, 4, 2, 1] %}
    SET LR13 CR0 ;;
    INC LR13 {{ 4 * n if n < 64 else 128 }} ;;
{% if n == 64 %}
    ADD LR13 LR13 LR13 ;;
{% endif %}
    BLT.S LR15 LR13 split_skip_{{b}}_{{n}} ;;
    SUB LR15 LR15 LR13 ; INC LR4 {{n}} ;;
split_skip_{{b}}_{{n}}:
{% endfor %}
{% else %}
split_{{b}}:
    BLT.S LR15 LR10 slot_{{b}} ;;
    SUB LR15 LR15 LR10 ; INC LR4 1 ; B split_{{b}} ;;
slot_{{b}}:
{% endif %}
{% if pack > 32 %}
    SET LR6 CR0 ;;
lane_{{b}}:
{% endif %}
{% for i in range(pack-1 if pack <= 32 else 1) %}
    BEQ LR15 CR0 vertical_{{b}} ;;
    INC LR6 {{ in0_d2 }} ; DEC LR15 1 {% if pack > 32 %}; B lane_{{b}}{% endif %} ;;
{% endfor %}
vertical_{{b}}:
{% endif %}
{% if padding == 0 and in0_d2 <= 128 %}
    {{ vertical(b ~ '_valid', 0, kh) }}
{% elif kh == 7 and in0_d2 > 128 %}
{% if cin == 3 %}
    BNE LR10 CR0 edge_{{b}} ; ADD LR14 LR6 LR2 ; SET LR9 LR4 ; SET LR12 CR0 ; LD.MULT.CYCLIC LR5 {{ cr.weights }} LR0 ;;
{% else %}
    BLT.S LR2 CR0 edge_{{b}} ;;
    BGE.S LR2 {{ cr.interior_end }}.L edge_{{b}} ;;
{% endif %}
    {{ vertical(b ~ '_interior', 0, kh) }}
{% if cin == 3 %}
    B store_{{b}} ;;
{% else %}
    B next_x_{{b}} ;;
{% endif %}
edge_{{b}}:
    {{ generic_vertical(b) }}
{% elif kh == 3 and padding == 1 and in0_d2 >= 2 and in0_d2 <= 128 %}
    BLT.S LR2 CR0 top_{{b}} ;;
    BGE.S LR2 {{ cr.ends }}.L bottom_{{b}} ;;
    {{ vertical(b ~ '_mid', 0, 3) }}
    B next_x_{{b}} ;;
top_{{b}}:
    {{ vertical(b ~ '_top', 1, 3) }}
    B next_x_{{b}} ;;
bottom_{{b}}:
    {{ vertical(b ~ '_bottom', 0, 2) }}
{% else %}
    {{ generic_vertical(b) }}
{% endif %}
    B next_x_{{b}} ;;
omit_x_{{b}}:
    ADD LR5 LR5 {{ cr.channels }}.H ;;
next_x_{{b}}:
{% if rolling %}
    {{ advance_packed('tap_' ~ b, 'LR4', 'LR6') }}
{% endif %}
    INC LR7 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.ends }}.H x_tap_{{b}} ;;
store_{{b}}:
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail ~ '.L' if b == ob-1 else full }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ; INC LR1 1 {% if fast32 %}; INC LR15 32{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR10 CR1 ; DEC LR1 1 ;;
{% if padding %}
    DEC LR2 {{ padding }} ;;
{% endif %}
output_y:
{% if rolling %}
    SET LR10 CR0 ; SET LR15 CR0 ;;
{% endif %}
{% if cin == 3 and kh == 7 and in0_d2 > 128 %}
    SET LR10 CR1 ; BLT.S LR2 CR0 y_edge ;;
    BGE.S LR2 {{ cr.interior_end }}.L y_edge ;;
    SET LR10 CR0 ;;
y_edge:
{% endif %}
    SET LR3 CR0 ;;
{% if padding %}
    DEC LR3 {{ padding }} ;;
{% endif %}
output_x:
    SET LR5 CR0 ;;
{% for b in range(ob) %}
    {{ block(b) }}
{% endfor %}
{% if rolling %}
    {{ advance_packed('output', 'LR10', 'LR15') }}
{% endif %}
    INC LR3 {{ stride }} ; BLT.S LR3 {{ cr.output_ends }}.L output_x ;;
    INC LR2 {{ stride }} ; BLT.S LR2 {{ cr.output_ends }}.H output_y ;;
    HALT ;;
{% endif %}
