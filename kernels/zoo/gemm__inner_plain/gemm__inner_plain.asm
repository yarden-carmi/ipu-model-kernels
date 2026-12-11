{% set t = s0_n // 128 %}
{% set kc = s0_k // 128 %}
{% set d = cr.full_one ~ '.L' %}
{% set one = cr.full_one ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set aq = cr.qf_affine ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set pq = cr.precise ~ '.H' %}
{% macro vec(q,op,src='R0',ds=d) %}
    MULT.VE LR0 CR1 0 LR0 {{ ds }} {{ q }} ; ACC.{{ op }}
{% endmacro %}
{% macro pair(base,ptr,q) %}
    ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ base }} {{ ptr }} ;;
    LD.MULT R0 {{ ptr }} {{ base }} ;;
    {{ vec(q,'SUB') }} ; INC {{ ptr }} 1 ; ACTIVATE.QUANTIZE identity {{ d }} {{ q }} {{ base }} {{ ptr }} ;;
{% endmacro %}
{% macro affine_add(start) %}
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    {{ vec(aq,'ADD') }} ; INC LR10 1 ;;
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    {{ vec(aq,'ADD') }} ; INC LR10 1 ;;
{% endmacro %}
{% macro agg(q,first=false) %}
    MULT.VE LR0 CR1 0 LR0 {{ d }} {{ q }} ; AGG.SUM{% if first %}.FIRST{% endif %} LR0 {{ d }}
{% endmacro %}
{% macro at(reg,offset) %}
    SET {{ reg }} CR0 ;;
    INC {{ reg }} {{ offset }} ;;
{% endmacro %}
{% macro mulpair(a,b,op='ADD',first=true) %}
    {{ at('LR9',2*t+a) }}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR14 ;;
    {{ at('LR9',2*t+b) }}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ aq }} ; ACC.{{ op }}{% if first and loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR14 R0 0 LR0 {{ d }} {{ aq }} ; ACC.{{ op }}{% if loop.first %} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }}{% endif %} ;;
    {% endfor %}
{% endmacro %}
{# Broadcast and scale the scalar accumulated at lane zero. #}
{% macro average() %}
    SET LR9 CR0 ; SET LR10 CR0 ;;
    INC LR9 {{ 2*t }} ; INC LR10 {{ 6*t }} ;;
    ACTIVATE.QUANTIZE identity {{ one }} {{ aq }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vec(aq,'SUB',ds=one) }} ; INC LR9 1 ; ACTIVATE.QUANTIZE identity {{ one }} {{ aq }} {{ cr.tmp }} LR9 ;;
    LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD.FIRST ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ; INC LR10 1 ; LD.MULT.CYCLIC LR10 {{ cr.affine }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ; DEC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ; INC LR10 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ; SET LR14 CR0 ;;
    INC LR14 128 ;;
    {% for i in range(5) %}
    {% if not loop.first %}INC LR0 1 ;{% endif %} LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
    {% endfor %}
    SET LR0 CR0 ;;
row:
    SET LR3 CR0 ; SET LR7 CR0 ; SET LR8 CR0 ;;
    SET LR10 CR0 ;;
tile:
    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ iq }} ; ACC.ADD.FIRST ; SET LR12 CR0 ;;
    INC LR12 2 ;;
    BEQ LR15 CR0 dot_setup ;;
    BEQ LR15 LR12 dot_setup ;;
    LD.MULT R0 LR11 {{ cr.partial }} ; SET LR9 LR11 ;;
    INC LR9 1 ;;
    {{ vec(aq,'ADD') }} ; LD.MULT R0 LR9 {{ cr.partial }} ;;
    {{ vec(aq,'ADD') }} ;;
dot_setup:
    SET LR4 LR1 ; SET LR6 CR0 ;;
    INC LR6 {{ kc }} ;;
dot_row:
    LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR5 CR0 ;;
    LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; DEC LR5 1 ; INC LR4 1 ;;
    {% for group in range(4) %}
    {% for i in range(31) %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0 ; INC LR3 1 ; INC LR5 1 ;;
    {% endfor %}
    MULT.RC.VE LR0 LR5 0 LR0 {{ d }} {{ iq }} ; ACC.ADD ; INC LR5 1 ; INC LR3 1 {% if not loop.last %}; LD.MULT.CYCLIC LR3 {{ cr.w }} LR0{% else %}; DEC LR6 1{% endif %} ;;
    {% endfor %}
    BLT.S CR0 LR6 dot_row ;;
    BLT.S LR15 LR12 finish_tile ;;
    SET LR9 LR11 ;;
    {{ pair(cr.partial,'LR9',aq) }}
    B next_tile ;;
finish_tile:
    {% if s0_bias %}{{ affine_add(0) }}{% endif %}
    LD.MULT R0 LR2 {{ cr.in1 }} ;;
    {{ vec(rq,'ADD') }} ;;
    {{ pair(cr.tmp,'LR8',aq) }}
    INC LR8 1 ;;
next_tile:
    INC LR11 2 ; INC LR2 1 ; INC LR7 1 ;;
    SET LR9 CR0 ;;
    INC LR9 {{ t }} ;;
    BLT.S LR7 LR9 tile ;;
    BLT.S LR15 LR12 normalize ;;
    B next_row ;;

normalize:
    SET LR8 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR0 {{ cr.tmp }} ;;
    INC LR6 {{ 2*t }} ;;
    {{ agg(aq,true) }} ; INC LR8 1 ;;
mean_sum:
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    {{ agg(aq) }} ; INC LR8 1 ;;
    BLT.S LR8 LR6 mean_sum ;;
    {{ average() }}
    {# Save the mean separately, then overwrite the row with centered values. #}
    SET LR9 CR0 ;;
    INC LR9 {{ 2*t+1 }} ;;
    {{ pair(cr.tmp,'LR9',aq) }}
    SET LR8 CR0 ;;
center:
    LD.MULT R0 LR8 {{ cr.tmp }} ; SET LR9 LR8 ; SET LR10 CR0 ;;
    INC LR10 {{ 2*t+1 }} ; INC LR9 1 ;;
    {{ vec(aq,'ADD.FIRST') }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vec(aq,'ADD') }} ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    {{ vec(aq,'SUB') }} ; INC LR10 1 ; LD.MULT R0 LR10 {{ cr.tmp }} ;;
    {{ vec(aq,'SUB') }} ;;
    {{ pair(cr.tmp,'LR8',aq) }}
    INC LR8 1 ;;
    BLT.S LR8 LR6 center ;;

    MULT.VE LR0 CR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
variance:
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    INC LR8 1 ; LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ aq }} ; AGG.SUM LR0 {{ d }} ;;
    {% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ aq }} ; AGG.SUM LR0 {{ d }} ;;
    {% endfor %}
    LD.MULT.CYCLIC LR8 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ d }} {{ aq }} ; AGG.SUM LR0 {{ d }} ; INC LR8 1 ;;
    BLT.S LR8 LR6 variance ;;
    {{ average() }}
    LD.MULT R0 LR10 {{ cr.affine }} ; SET LR9 CR0 ;;
    INC LR9 {{ 2*t+3 }} ;;
    {{ at('LR8',2*t+7) }}
    {{ vec(aq,'ADD') }} ;;
    {{ pair(cr.tmp,'LR8',aq) }}
    {{ vec(aq,'ADD') }} ; ACTIVATE.QUANTIZE rsqrt {{ d }} {{ pq }} {{ cr.tmp }} LR9 ;;
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vec(pq,'ADD.FIRST') }} ;;
    {{ pair(cr.tmp,'LR9',aq) }}
    {# Newton refinement: y <- y + (y/2)(1 - v*y*y). #}
    {% for iteration in range(1) %}
    {{ mulpair(3,3) }}
    {{ at('LR9',2*t+9) }}
    {{ pair(cr.tmp,'LR9',aq) }}
    {{ mulpair(7,9) }}
    {{ at('LR9',2*t+9) }}
    {{ pair(cr.tmp,'LR9',aq) }}
    {{ at('LR9',2*t+3) }}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR14 ;;
    {{ at('LR10',6*t+3) }}
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD.FIRST ;;
    MULT.RC.VE LR14 LR0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ;;
    {{ at('LR9',2*t+11) }}
    {{ pair(cr.tmp,'LR9',aq) }}
    {{ vec(aq,'ADD') }} ;;
    {{ at('LR9',2*t+3) }}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vec(aq,'ADD') }} ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vec(aq,'ADD') }} ;;
    {{ mulpair(11,9,'SUB',false) }}
    {{ at('LR9',2*t+3) }}
    {{ pair(cr.tmp,'LR9',aq) }}
    {% endfor %}

    {# Keep both reciprocal-deviation pieces resident across all channel tiles. #}
    ADD LR12 LR14 LR14 ;;
    ADD LR13 LR12 LR14 ; DEC LR9 1 ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR12 ;;
    INC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR13 ;;
    SET LR8 CR0 ; SET LR10 CR0 ; SET LR7 LR2 ;;
    DEC LR7 {{ t }} ; INC LR10 {{ 2*t }} ; SET LR4 LR14 ;;
output:
    {# Combine reciprocal deviation and gamma before multiplying the centered pair. #}
    LD.MULT R0 LR10 {{ cr.affine }} ;;
    {% for i in range(2) %}
    MULT.RC.VV LR12 R0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ; INC LR10 1 ;;
    {% if loop.first %}LD.MULT R0 LR10 {{ cr.affine }} ;;{% endif %}
    {% endfor %}
    SET LR9 CR0 ;;
    INC LR9 {{ 2*t+5 }} ;;
    {{ pair(cr.tmp,'LR9',aq) }}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR4 ;;
    DEC LR9 1 ; LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    {% for i in range(2) %}
    LD.MULT R0 LR8 {{ cr.tmp }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    MULT.RC.VV LR4 R0 0 LR0 {{ d }} {{ aq }} ; ACC.ADD ; INC LR8 1 ;;
    {% endfor %}
    {% if t > 1 %}INC LR10 {{ 2*t-2 }} ;;{% endif %}
    {{ affine_add(0) }}
    DEC LR10 {{ 2*t }} ;;
    ACTIVATE.QUANTIZE {{ act_out0|default('identity') }} {{ d }} {{ oq }} {{ cr.out0 }} LR7 ;;
    INC LR7 1 ;;
    BLT.S LR7 LR2 output ;;
next_row:
    INC LR1 {{ kc }} ;;
    {% macro number(r,n) %}
    SET {{r}} CR0 ;;
    {% for bit in range(n.bit_length()-1,-1,-1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}
    {% if (n // 2**bit) % 2 %}INC {{r}} 1 ;;{% endif %}
    {% endfor %}
    {% endmacro %}
    {{ number('LR9',s0_m*t) }}
    BLT.S LR2 LR9 row ;;
    HALT ;;
