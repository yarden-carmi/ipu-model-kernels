{% set f = cr.full ~ '.L' %}
{% set t = cr.tail ~ '.L' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set q = cr.qf_out0 ~ '.L' %}
{% macro ve(src='CR1', fmt=q) -%}
MULT.VE LR0 {{ src }} 0 LR0 {{ f }} {{ fmt }}
{%- endmacro %}
{% macro rv(slot='LR0', src='CR1', fmt=q) -%}
MULT.RC.VE {{ slot }} {{ src }} 0 LR0 {{ f }} {{ fmt }}
{%- endmacro %}
{% macro vv(slot='LR0', reg='R0') -%}
MULT.RC.VV {{ slot }} {{ reg }} 0 LR0 {{ f }} {{ q }}
{%- endmacro %}
{% macro save(ptr, ds=f, fn='identity') -%}
ACTIVATE.QUANTIZE {{ fn }} {{ ds }} {{ q }} {{ cr.tmp }} {{ ptr }}
{%- endmacro %}
{% macro split(ptr, ds=f) %}
    {{ save(ptr,ds) }} ;;
    LD.MULT R0 {{ ptr }} {{ cr.tmp }} ;;
    {{ ve() }} ; ACC.SUB ; INC {{ ptr }} 1 ; {{ save(ptr,ds) }} ;;
{% endmacro %}
{% macro weight(src, bias=false, branch='') %}
    {{ rv('LR0',src,qi) }} ; ACC.ADD{% if bias %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{% if not bias %} ; INC LR3 1{% endif %} ;;
    {{ rv('LR0',src,qi) }} ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1{{ branch }} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR10 {{ cr.rows }} ; SET LR11 CR0 ;;
    INC LR11 127 ;;
    {% for i in range(5) %}
    LD.LUT {{ i }} {{ cr.lut_rsqrt }} LR0 ;;
    {% if not loop.last %}INC LR0 1 ;;{% endif %}
    {% endfor %}
    SET LR0 CR0 ;;
row:
    SET LR4 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR12 LR5 ;;
    DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR9 CR0 ;;
    INC LR9 24 ;;
tile:
    {{ weight('CR1',true,' ; SET LR2 LR8') }}
    {% for i in range(s0_k // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane_{{ i }}:
    {{ weight('LR3',false,' ; BLT.S LR3 LR11 lane_' ~ i) }}
    INC LR2 1 ;;
    {% endfor %}
    LD.MULT R0 LR12 {{ cr.in1 }} ;;
    {{ ve('CR1',qr) }} ; ACC.ADD ; DEC LR6 1 ;;
    BEQ LR6 CR0 last_residual ;;
    {{ split('LR9') }}
    INC LR9 1 ; INC LR12 1 ; B tile ;;
last_residual:
    {{ split('LR9',t) }}
    INC LR8 {{ s0_k // 128 }} ;;

    {# Accumulate both residual planes of each tile into the row mean. #}
    SET LR9 CR0 ; SET LR6 {{ cr.tiles }} ;;
    INC LR9 24 ; {{ ve('CR0') }} ; ACC.ADD.FIRST ;;
sum_tile:
    DEC LR6 1 ; BEQ LR6 CR1 sum_last ;;
    {% macro sum_pair(ds) %}
    {% for p in range(2) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ ve() }} ; AGG.SUM LR0 {{ ds }} ; INC LR9 1 ;;
    {% endfor %}
    {% endmacro %}
    {{ sum_pair(f) }}
    B sum_tile ;;
sum_last:
    {{ sum_pair(t) }}
    {% macro average(dest) %}
    SET LR1 CR0 ; SET LR2 CR0 ; {{ save('LR1') }} ;;
    LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ ve() }} ; ACC.SUB ; INC LR1 1 ; {{ save('LR1') }} ;;
    LD.MULT R1 LR1 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.norm_constants }} LR0 ;;
    {% for p in range(3) %}
    {{ rv('LR0','LR0') }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ;;
    {{ rv('LR0','LR13') }} ; ACC.ADD{% if not loop.last %} ; INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.norm_constants }} LR0{% endif %} ;;
    {% endfor %}
    SET LR1 CR0 ;;
    INC LR1 {{ dest }} ;;
    {% endmacro %}
    SET LR13 CR0 ;;
    INC LR13 128 ;;
    {{ average(2) }}
    {{ split('LR1') }}

    {# Center each tile and keep its rounding residual for variance and output. #}
    SET LR9 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR1 CR0 ;;
    INC LR9 24 ; INC LR1 2 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
center:
    LD.MULT R0 LR9 {{ cr.tmp }} ; SET LR2 LR9 ;;
    {{ ve() }} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ ve() }} ; ACC.ADD ;;
    {{ rv() }} ; ACC.SUB ;;
    {{ rv('LR13') }} ; ACC.SUB ; DEC LR6 1 ; BEQ LR6 CR1 center_last ;;
    {{ split('LR9') }}
    INC LR9 1 ; B center ;;
center_last:
    {{ split('LR9',t) }}

    SET LR9 CR0 ; SET LR6 {{ cr.tiles }} ;;
    INC LR9 24 ; {{ ve('CR0') }} ; ACC.ADD.FIRST ;;
sq_tile:
    DEC LR6 1 ; BEQ LR6 CR1 sq_last ;;
    {% macro squares(ds) %}
    LD.MULT R0 LR9 {{ cr.tmp }} ;;
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    INC LR9 1 ;;
    {{ vv() }} ; AGG.SUM LR0 {{ ds }} ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {% for i in range(2) %}{{ vv() }} ; AGG.SUM LR0 {{ ds }} ;;{% endfor %}
    LD.MULT.CYCLIC LR9 {{ cr.tmp }} LR0 ;;
    INC LR9 1 ;;
    {{ vv() }} ; AGG.SUM LR0 {{ ds }} ;;
    {% endmacro %}
    {{ squares(f) }}
    B sq_tile ;;
sq_last:
    {{ squares(t) }}
    {{ average(4) }}
    INC LR2 1 ; LD.MULT R0 LR2 {{ cr.norm_constants }} ;;
    {{ ve() }} ; ACC.ADD ; {{ save('LR1',f,'rsqrt') }} ;;
    INC LR1 4 ;;
    {{ split('LR1') }}

    {# Refine the inverse square root with two Newton steps. #}
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 4 ; INC LR2 {{ 6 * ((s0_n + 127) // 128) + 4 }} ;;
    LD.MULT.CYCLIC LR2 {{ cr.norm_constants }} LR13 ;;
    {% for iteration in range(2) %}
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ; SET LR2 CR0 ;;
    INC LR2 8 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ vv() }} ; ACC.ADD.FIRST ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ vv() }} ; ACC.ADD{% if iteration %} ; SET LR3 LR1{% endif %} ;;
    {% if iteration %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{ cr.tmp }} LR13 ;;
    DEC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ vv('LR13') }} ; ACC.ADD ; INC LR2 1 ; LD.MULT R0 LR2 {{ cr.tmp }} ;;
    {{ vv('LR13') }} ; ACC.ADD ;;
    {% endif %}
    {% for stage in range(2) %}
    SET LR3 CR0 ;;
    INC LR3 10 ;;
    {{ split('LR3') }}
    LD.MULT R1 LR3 {{ cr.tmp }} ;;
    DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    {{ vv() }} ; ACC.ADD.FIRST ;;
    {{ vv('LR0','R1') }} ; ACC.ADD ;;
    {% if iteration %}
    {{ vv('LR13') }} ; ACC.ADD ;;
    {{ vv('LR13','R1') }} ; ACC.ADD ;;
    {% endif %}
    {% endfor %}
    SET LR3 CR0 ; SET LR2 CR0 ;;
    INC LR3 10 ; INC LR2 {{ 6 * ((s0_n + 127) // 128) + 4 }} ; LD.MULT.CYCLIC LR2 {{ cr.norm_constants }} LR13 ;;
    {{ split('LR3') }}
    LD.MULT R0 LR3 {{ cr.tmp }} ;;
    {{ vv('LR13') }} ; ACC.SUB.FIRST ; DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    {{ vv('LR13') }} ; ACC.SUB ;;
    {{ rv() }} ; ACC.ADD ;;
    LD.MULT R0 LR2 {{ cr.norm_constants }} ;;
    {{ vv('LR0') }} ; ACC.ADD ;;
    {% if iteration %}
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    {{ rv() }} ; ACC.ADD ; DEC LR1 1 ;;
    {{ vv() }} ; ACC.ADD ;;
    {% endif %}
    {{ split('LR1') }}
    DEC LR1 1 ;;
    {% endfor %}

    SET LR9 CR0 ; SET LR6 {{ cr.tiles }} ; SET LR2 CR0 ;;
    INC LR9 24 ; INC LR2 4 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    ADD LR7 LR2 {{ cr.tiles }} ;;
    ADD LR7 LR7 {{ cr.tiles }} ;;
    ADD LR7 LR7 {{ cr.tiles }} ;;
normalize:
    SET LR3 CR0 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    INC LR3 6 ;;
    {{ vv() }} ; ACC.ADD.FIRST ; INC LR9 1 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vv() }} ; ACC.ADD ; INC LR9 1 ;;
    INC LR1 1 ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
    {{ vv('LR13') }} ; ACC.ADD ; DEC LR9 2 ; LD.MULT R0 LR9 {{ cr.tmp }} ;;
    {{ vv('LR13') }} ; ACC.ADD ; INC LR9 2 ; DEC LR1 1 ;;
    {{ split('LR3') }}
    LD.MULT R1 LR3 {{ cr.tmp }} ;;
    DEC LR3 1 ; LD.MULT R0 LR3 {{ cr.tmp }} ;;
    {% for p in range(3) %}
    LD.MULT.CYCLIC LR2 {{ cr.norm_constants }} LR13 ;;
    {{ vv('LR13') }} ; ACC.ADD{% if loop.first %}.FIRST{% endif %} ; INC LR2 1 ;;
    {{ vv('LR13','R1') }} ; ACC.ADD ;;
    {% endfor %}
    {% for p in range(3) %}
    LD.MULT R0 LR7 {{ cr.norm_constants }} ;;
    {{ ve() }} ; ACC.ADD ; INC LR7 1 ;;
    {% endfor %}
    DEC LR6 1 ; BEQ LR6 CR1 final_tile ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ f }} {{ q }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; B normalize ;;
final_tile:
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ t }} {{ q }} {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR10 1 ; BNE LR10 CR1 row ;;
    HALT ;;
