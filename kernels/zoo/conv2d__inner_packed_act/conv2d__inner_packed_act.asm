{% set ip = 128 // in0_d3 %}
{% set cap = [out0_d2, 128 // out0_d3] | min %}
{% set op = (cap if out0_d2 % cap == 0 else 1) - (1 if out0_d3 == 32 and out0_d2 % 4 == 0 and out0_d1 <= 96 else 0) %}
{% set span = 1 + (ip + 1) // ip %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}

{# Each coefficient row is a horizontal stencil on one packed source row.
   Aggregate it straight into its final output pixel, without quantizing partials. #}
{% macro source(tag, s) %}
    BLT.S LR9 CR0 skip_{{ tag }}_{{ s }} ;;
    ADD LR12 LR10 LR9 ; BGE.S LR9 {{ cr.stepc }} skip_{{ tag }}_{{ s }} ;;
    LD.MULT.CYCLIC LR12 {{ cr.in0 }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.weights }} ; SET LR12 LR7 ;;
x_{{ tag }}_{{ s }}:
    MULT.RC.VV LR0 R0 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; INC LR12 1 ; LD.MULT R1 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    MULT.RC.VV LR0 R1 0 LR0 {{ full }} {{ qi }} ; AGG.SUM LR12 {{ full }} ; BLT.S LR12 LR8 x_{{ tag }}_{{ s }} ; LD.MULT R0 LR11 {{ cr.weights }} ; INC LR11 1 ;;
    {% if s + 1 < span %}INC LR9 1 ; B after_{{ tag }}_{{ s }} ;;{% else %}
    B after_{{ tag }}_{{ s }} ;;
    {% endif %}
skip_{{ tag }}_{{ s }}:
    INC LR11 {{ out0_d3 }} {% if s + 1 < span %}; INC LR9 1{% endif %} ;;
    INC LR11 {{ out0_d3 }} ;;
after_{{ tag }}_{{ s }}:
{% endmacro %}

{% macro pixel_row(tag, lane) %}
    SET LR7 CR0 ; SET LR10 LR3 ; SET LR11 LR5 ;;
    {% if lane %}INC LR7 {{ lane - 1 }}{% else %}DEC LR7 1{% endif %} ;;
    SET LR8 LR7 ;;
    INC LR8 {{ out0_d3 }} ;;
ci_{{ tag }}:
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
{% endmacro %}

{% macro output(tag, count, ds) %}
    LD.MULT R0 LR2 {{ cr.weights }} ; ADD LR12 LR2 CR1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R1 LR12 {{ cr.weights }} ;;
    SET LR12 CR0 ;;
    INC LR12 128 ;;
    MULT.VE LR12 CR1 0 LR0 {{ full }} {{ qi }} ; ACC.ADD ;;
    {% for j in range(count) %}{{ pixel_row(tag ~ j, j * out0_d3) }}{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR13 CR0 ; SET LR15 CR0 ;;
channel:
    {% if cin > groups %}ADD LR14 LR3 {{ cr.groupstep }} ;;{% endif %}
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR5 LR2 ;;
    DEC LR4 1 ; INC LR6 {{ ip - 1 }} ; INC LR5 2 ;;
    {% for p in range(ip - 1) %}ADD LR5 LR5 {{ cr.phase }} ;;{% endfor %}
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
