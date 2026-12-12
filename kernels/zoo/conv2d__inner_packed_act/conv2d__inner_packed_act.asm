{% set ip = 128 // in0_d3 %}
{% set cap = [out0_d2, 128 // out0_d3] | min %}
{% set op = (cap if out0_d2 % cap == 0 else 1) - (1 if out0_d3 == 32 and out0_d2 % 4 == 0 and out0_d1 <= 96 else 0) %}
{% set span = 1 + (ip + 1) // ip %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set reuse = stride == 1 and cin == groups == cout and ip == op and ip > 1 and in0_d2 == out0_d2 and out0_d2 % op == 0 %}
{% set fused = reuse and ip >= 4 and in0_d3 == out0_d3 %}

{% if fused %}
{# The center scanline uses three vector windows. Vertical taps use
   sparse dot products because the packed pitch need not be a legal shift. #}
{% set dots = (ip + 2) * out0_d3 + 8 %}
{% macro fused_line(j) %}
    {% set halo = 'LR0' if j == 0 else ('LR14' if j == ip - 1 else '') %}
    SET LR12 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR11 {{ cr.weights }} ;;
    {% if j %}INC LR12 {{ j * out0_d3 - 1 }}{% else %}DEC LR12 1{% endif %} ; INC LR7 {{ (j + 1) * out0_d3 - (1 if halo else 2) }} ;;
dot_{{ j }}:
    {% if halo %}
    MULT.RC.VV LR6 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ; INC LR12 1 ;;
    MULT.RC.VV {{ halo }} R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ; BLT.S LR12 LR7 dot_{{ j }} ;;
    {% else %}
    MULT.RC.VV LR6 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ; INC LR12 1 ; BLT.S LR12 LR7 dot_{{ j }} ;;
    {% endif %}
{% endmacro %}

    SET LR0 CR0 ; SET LR3 CR0 ; SET LR2 CR0 ;;
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
fused_channel:
    SET LR13 LR3 ; SET LR4 LR3 ; SET LR15 LR2 ;;
    INC LR4 {{ in0_d2 // ip - 1 }} ; INC LR15 {{ dots // 2 }} ;;
    INC LR15 {{ dots - dots // 2 }} ;;
fused_pack:
    LD.MULT.CYCLIC LR3 {{ cr.in0 }} LR6 ; BGE.S LR13 LR3 fused_top ;;
    SET LR9 LR3 ;;
    DEC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR0 ; B fused_after_top ;;
fused_top:
    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR0 ;;
fused_after_top:
    SET LR9 LR3 ; BGE.S LR3 LR4 fused_bottom ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.in0 }} LR14 ; B fused_after_bottom ;;
fused_bottom:
    LD.MULT.CYCLIC LR15 {{ cr.weights }} LR14 ;;
fused_after_bottom:
    LD.MULT R0 LR2 {{ cr.weights }} ; SET LR11 LR2 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; INC LR11 1 ; LD.MULT R1 LR11 {{ cr.weights }} ;;
    MULT.VE LR6 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} ; SET LR5 LR6 ;;
    {% for dx in range(-1, 2) %}
    {% for digit in range(2) %}
    MULT.RC.VV LR5 R0 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ; INC LR11 1 ; LD.MULT R0 LR11 {{ cr.weights }} {% if digit == 0 %}; {{ 'DEC' if dx == -1 else 'INC' }} LR5 1{% endif %} ;;
    {% endfor %}
    {% endfor %}
    {% for j in range(ip) %}
    {{ fused_line(j) }}
    {% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ;;
    BLT.S LR3 LR4 fused_pack ; INC LR3 1 ;;
    ADD LR2 LR2 {{ cr.wrstep }} ; BLT.S LR3 {{ cr.total }} fused_channel ;;
    HALT ;;
{% else %}
{# Each coefficient row is a horizontal stencil on one packed source row.
   Aggregate it straight into its final output pixel, without quantizing partials. #}
{% macro source(tag, s, slot='LR0', single=false) %}
    BLT.S LR9 CR0 skip_{{ tag }}_{{ s }} ;;
    {% if reuse %}
    BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    {% else %}
    ADD LR12 LR10 LR9 ; BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    {% endif %}
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR7 ;;
    {% if single %}DEC LR8 1 ;;{% endif %}
x_{{ tag }}_{{ s }}:
    {% if single %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; INC LR11 2 ; LD.MULT R0 LR11 {{ cr.weights }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ;;
    {% else %}
    MULT.RC.VV {{ slot }} R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV {{ slot }} R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    {% endif %}
    {% if single %}INC LR8 1 ;;{% endif %}
    {% if s + 1 < span %}INC LR9 1 ; B after_{{ tag }}_{{ s }} ;;{% else %}
    B after_{{ tag }}_{{ s }} ;;
    {% endif %}
skip_{{ tag }}_{{ s }}:
    INC LR11 {{ out0_d3 }} {% if s + 1 < span %}; INC LR9 1{% endif %} ;;
    INC LR11 {{ out0_d3 }} ;;
after_{{ tag }}_{{ s }}:
{% endmacro %}

{% macro pixel_row(tag, lane) %}
    {% if reuse %}
    {% set j = lane // out0_d3 %}
    {% set p = (j - 1) % ip %}
    SET LR7 CR0 ; SET LR11 LR2 ; SET LR9 LR4 ;;
    INC LR11 2 {% if j %}; INC LR9 1{% endif %} ;;
    {% for i in range(p) %}ADD LR11 LR11 {{ cr.phase }} ;;{% endfor %}
    {% else %}
    SET LR7 CR0 ; SET LR10 LR3 ; SET LR11 LR5 ;;
    {% endif %}
    {% if lane %}INC LR7 {{ lane - 1 }}{% else %}DEC LR7 1{% endif %} ;;
    SET LR8 LR7 ;;
    INC LR8 {{ out0_d3 }} ;;
ci_{{ tag }}:
    {% if reuse %}
    {% for s in range(1 + (p + 2) // ip) %}
    {{ source(tag, s, ['LR6', 'LR0', 'LR14'][(1 if j else 0) + s], (j == 0 and s == 0) or (j == ip - 1 and s == 1)) }}
    {% endfor %}
    {% else %}
    SET LR9 LR4 ;;
    {% for s in range(span) %}{{ source(tag, s) }}{% endfor %}
    {% if cin > groups %}
    ADD LR10 LR10 {{ cr.stepc }} ;;
    BLT.S LR10 LR14 ci_{{ tag }} ;;
    {% endif %}
    {% if stride // ip %}INC LR4 {{ stride // ip }} ;;{% endif %}
    {% if stride % ip %}
    INC LR6 {{ stride % ip }} ; ADD LR5 LR5 {{ cr.phase }} ;;
    {% if stride % ip == 2 %}ADD LR5 LR5 {{ cr.phase }} ;;{% endif %}
    SET LR12 CR0 ;;
    INC LR12 {{ ip }} ;;
    BLT.S LR6 LR12 phase_ok_{{ tag }} ;;
    INC LR4 1 ; DEC LR6 {{ ip }} ;;
    {% for i in range(ip) %}SUB LR5 LR5 {{ cr.phase }} ;;{% endfor %}
phase_ok_{{ tag }}:
    {% endif %}
    {% endif %}
{% endmacro %}

{% macro output(tag, count, ds) %}
    {% if reuse %}
    {# Keep the three packed rows resident across all output phases. #}
    ADD LR10 LR3 LR4 ; SET LR9 LR4 ; BLT.S LR4 CR0 prev_done_{{ tag }} ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR6 ;;
prev_done_{{ tag }}:
    INC LR10 1 ; INC LR9 2 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR0 ; BGE.S LR9 {{ cr.stepc }} next_done_{{ tag }} ;;
    INC LR10 1 ;;
    LD.MULT.CYCLIC LR10 {{ cr.in0 }} LR14 ;;
next_done_{{ tag }}:
    {% endif %}
    LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR12 LR2 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.weights }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for j in range(count) %}{{ pixel_row(tag ~ j, j * out0_d3) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 {% if reuse %}; INC LR4 1{% endif %} ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
    {% if reuse %}
    SET LR6 CR0 ; SET LR14 CR0 ;;
    INC LR6 128 ; INC LR14 255 ;;
    INC LR14 1 ;;
    {% endif %}
channel:
    {% if cin > groups %}ADD LR14 LR3 {{ cr.groupstep }} ;;{% endif %}
    {% if reuse %}
    SET LR4 CR0 ;;
    DEC LR4 1 ;;
    {% else %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ; INC LR6 {{ ip - 1 }} ; INC LR5 2 ;;
    {% for p in range(ip - 1) %}ADD LR5 LR5 {{ cr.phase }} ;;{% endfor %}
    {% endif %}
    {% set rows = (out0_d2 + op - 1) // op %}
    {% if rows > 1 or out0_d2 % op == 0 %}
    INC LR13 {{ out0_d2 // op }} ;;
packed:
    {{ output('body', op, cr.tail) }}
    BLT.S LR1 LR13 packed ;;
    {% endif %}
    {% if out0_d2 % op %}
    {{ output('tail', out0_d2 % op, cr.last) }}
    INC LR13 1 ;;
    {% endif %}
    ADD LR2 LR2 {{ cr.wrstep }} ; INC LR15 1 ; BGE.S LR1 {{ cr.total }} done ;;
    BLT.S LR15 {{ cr.co }} channel ;;
    ADD LR3 LR3 {{ cr.groupstep }} ; SET LR15 CR0 ; B channel ;;
done:
    HALT ;;
{% endif %}
