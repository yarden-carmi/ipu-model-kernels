{% set pack = 128 // out0_d1 %}
{% set width = out0_d3 %}
{% set ipack = 128 // in0_d3 %}
{% set full_groups = width // pack %}
{% set tail = width % pack %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% macro tap(slots, ds, ahead) %}
{% for slot in range(slots) %}
    MULT.RC.VE LR0 LR10 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD {% if slot %}; INC LR10 1 {% endif %}{% if not loop.last %}; LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1 {% elif ahead %}; ADD LR4 LR4 {{ cr.stride }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; DEC LR6 1 {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro pixel_group(slots, ds, label) %}
    LD.MULT R0 LR3 {{ cr.in1 }} ; SET LR4 LR2 ; SET LR5 CR0 ; SET LR6 {{ cr.s0_k }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ cr.qf_in1 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR8 {{ cr.w }} LR0 ; SET LR10 LR1 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{ ds }} {{ iq }} ; ACC.ADD ; LD.MULT R0 LR4 {{ cr.in0 }} ;;
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; BEQ LR6 CR1 {{ label }}_drain ;;
{{ label }}_tap:
    {{ tap(slots, ds, true) }}
    LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; SET LR10 LR1 ; INC LR5 {{ 1 + pack - slots }} ; BNE LR6 CR1 {{ label }}_tap ;;
{{ label }}_drain:
    {{ tap(slots, ds, false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR3 ; INC LR1 {{ slots }} ;;
    INC LR3 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR8 {{ cr.bias_row }} ; SET LR9 CR0 ;;
    SET LR11 CR0 ;;
    INC LR11 {{ out0_d2 }} ;;
height:
{% if full_groups %}
    SET LR12 CR0 ;;
    INC LR12 {{ full_groups }} ;;
group:
    {{ pixel_group(pack, cr.full ~ '.L', 'full') }}
    DEC LR12 1 ; BNE LR12 CR1 group ;;
{% endif %}
{% if tail %}
    {{ pixel_group(tail, cr.tail ~ '.L', 'tail') }}
{% endif %}
    DEC LR11 1 ; BEQ LR11 CR1 done ;;
    INC LR9 1 ; SET LR13 CR0 ;;
    INC LR13 {{ ipack }} ;;
    BLT.S LR9 LR13 height ;;
    SET LR9 CR0 ; SET LR1 CR0 ; INC LR2 1 ; B height ;;
done:
    HALT ;;
