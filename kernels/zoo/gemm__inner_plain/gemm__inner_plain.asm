{% set f = cr.ds ~ '.L' %}
{% set t = cr.ds ~ '.H' %}
{% set s = cr.scalar ~ '.L' %}
{% set q = cr.scalar ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% set act = act_out0 | default('identity') %}
{% macro ve(op, src='R0', fmt=q, ds=f) %}
    MULT.VE {{ 'LR0' if src == 'R0' else src }} CR1 0 LR0 {{ ds }} {{ fmt }} ; ACC.{{ op }}
{%- endmacro %}
{% macro encode(ptr, ds=f) %}
    ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    INC {{ ptr }} 1 ;;
    {{ ve('SUB') }} ; ACTIVATE.QUANTIZE identity {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }} ;;
{% endmacro %}
{% macro load_pair(ptr) %}
    LD.MULT.CYCLIC {{ ptr }} {{ cr.tmp }} LR0 ;;
    INC {{ ptr }} 1 ; LD.MULT.CYCLIC {{ ptr }} {{ cr.tmp }} LR1 ;;
    INC {{ ptr }} 1 ;;
{% endmacro %}
{% macro average() %}
    SET LR9 CR0 ;;
    {{ encode('LR9', s) }}
    SET LR9 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ;;
    {{ load_pair('LR9') }}
    {% for j in range(2) %}
    LD.MULT R0 LR2 {{ cr.coeff }} ; INC LR2 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    {% endfor %}
    INC LR2 1 ;;
{% endmacro %}
{% macro lut(base) %}
    SET LR9 CR0 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ base }} LR9 ;;
    INC LR9 1 ;;
    {% endfor %}
{% endmacro %}
{% macro weight() %}LD.MULT.CYCLIC LR5 {{ cr.w }} LR0 ; INC LR5 1{% endmacro %}
{% macro dot(scalar, op='ADD') %}
    MULT.RC.VE LR0 {{ scalar }} 0 LR0 {{ f }} {{ qi }} ; ACC.{{ op }}
{%- endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR7 CR0 ;;
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR1 128 ; DEC LR7 1 ;;
row:
    SET LR5 CR0 ; SET LR6 LR14 ; SET LR8 CR0 ;;
    INC LR8 8 ; DEC LR5 1 ;;
tile:
    {{ weight() }} ; SET LR4 LR10 ; SET LR3 {{ cr.dot_setup }}.L ;;
    SET LR9 LR1 ;;
    DEC LR9 3 ; DEC LR4 1 ;;
    {{ dot('CR1','ADD.FIRST') }} ; {{ weight() }} ;;
k_row:
    SET LR2 {{ cr.dot_setup }}.H ; LD.MULT R0 LR4 {{ cr.in0 }} ; INC LR4 1 ;;
k_lane:
    {{ dot('LR2') }} ; {{ weight() }} ; INC LR2 1 ; BLT.S LR2 LR9 k_lane ;;
    {{ dot('LR2') }} ; INC LR2 1 ; DEC LR3 1 ; BEQ LR3 CR1 linear_done ;;
    {{ weight() }} ; B k_row ;;
linear_done:
    LD.MULT R0 LR7 {{ cr.in1 }} ; INC LR7 1 ;;
    {{ ve('ADD', 'R0', cr.qf_in1 ~ '.L') }} ;;
    {{ encode('LR8') }}
    INC LR8 1 ; DEC LR6 1 ; BNE LR6 CR1 tile ;;
    SUB LR7 LR7 LR14 ; SET LR8 CR0 ; SET LR6 LR14 ;;
    INC LR8 7 ; MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
sum_tiles:
    {% for j in range(2) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ; INC LR8 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
    {% endfor %}
    DEC LR6 1 ; BNE LR6 CR1 sum_tiles ;;
    {{ average() }}
    SET LR9 CR0 ;;
    {{ encode('LR9', s) }}
    SET LR8 CR0 ; SET LR6 LR14 ;;
    INC LR8 8 ;;
center_tiles:
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    {{ ve('ADD.FIRST') }} ; LD.MULT R0 LR8 {{ cr.tmp }} ; INC LR8 1 ;;
    DEC LR8 1 ;;
    {{ ve('ADD') }} ; SET LR9 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    {% for j in range(2) %}
    MULT.EE LR0 CR1 0 LR0 {{ f }} {{ q }} ; ACC.SUB{% if loop.first %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }}{% endif %} ;;
    {% endfor %}
    {# Mask the padding when storing the final centered tile. #}
    {% if out0_d2 % 128 %}BEQ LR6 CR1 center_tail ;;{% endif %}
    {{ encode('LR8') }}
    INC LR8 1 ; DEC LR6 1 ; BNE LR6 CR1 center_tiles ;;
    {% if out0_d2 % 128 %}
    B centered ;;
center_tail:
    {{ encode('LR8', t) }}
centered:
    {% endif %}
    SET LR8 CR0 ; SET LR6 LR14 ;;
    INC LR8 7 ; MULT.VE LR0 CR0 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
var_tiles:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; INC LR8 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; SET LR9 LR8 ;;
    INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {% for j in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ; INC LR8 1 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ q }} ; AGG.SUM LR0 {{ f }} ; DEC LR6 1 ; BNE LR6 CR1 var_tiles ;;
    {{ average() }}
    LD.MULT R0 LR2 {{ cr.coeff }} ;;
    {{ ve('ADD') }} ;;
    {{ lut(cr.lut_rsqrt) }}
    SET LR9 CR0 ;;
    INC LR9 2 ;;
    ACTIVATE.QUANTIZE rsqrt {{ s }} {{ q }} {{ cr.tmp }} LR9 ;;
    LD.MULT R1 LR9 {{ cr.tmp }} ; SET LR8 CR0 ; SET LR6 LR14 ; SET LR5 CR0 ;;
    INC LR8 8 ; INC LR5 2 ;;
affine_tiles:
    {{ load_pair('LR8') }}
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR1 LR1 0 LR0 {{ f }} {{ q }} ; ACC.ADD ; SET LR9 CR0 ;;
    INC LR9 3 ;;
    {{ encode('LR9') }}
    DEC LR9 1 ;;
    {{ load_pair('LR9') }}
    {% for j in range(2) %}
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR1 R0 0 LR0 {{ f }} {{ q }} ; ACC.ADD ;;
    {% endfor %}
    {% for j in range(2) %}
    LD.MULT R0 LR5 {{ cr.coeff }} ; INC LR5 1 ;;
    {{ ve('ADD') }} ;;
    {% endfor %}
    {% if out0_d2 % 128 %}BEQ LR6 CR1 out_tail ;;{% endif %}
    ACTIVATE.QUANTIZE {{ act }} {{ f }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ; DEC LR6 1 ; BNE LR6 CR1 affine_tiles ;;
    {% if out0_d2 % 128 %}
    B next_row ;;
out_tail:
    ACTIVATE.QUANTIZE {{ act }} {{ t }} {{ qo }} {{ cr.out0 }} LR7 ; INC LR7 1 ;;
next_row:
    {% endif %}
    DEC LR15 1 ; BEQ LR15 CR1 finished ;;
    {% if in0_d0 > 1 %}
    INC LR11 1 ;;
    BNE LR11 {{ cr.in0_d1 }} next_input ;;
    SUB LR10 LR10 LR12 ; SET LR11 CR0 ; B row ;;
next_input:
    {% endif %}
    ADD LR10 LR10 LR13 ; B row ;;
finished:
    HALT ;;
