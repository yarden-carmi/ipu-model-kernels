{% set f = cr.ds_pair ~ '.L' %}
{% set one = cr.ds_pair ~ '.H' %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set qr = cr.qf_in1 ~ '.L' %}
{% set qo = cr.qf_out0 ~ '.L' %}
{% macro vec(op='ADD', q=qi, src='CR1') -%}
MULT.VE LR0 {{ src }} 0 LR0 {{ f }} {{ q }} ; ACC.{{ op }}
{%- endmacro %}
{% macro scalar(idx,op='ADD') -%}
MULT.EE {{ idx }} CR1 0 LR0 {{ f }} {{ qi }} ; ACC.{{ op }}
{%- endmacro %}
{% macro put(base, index, q=qi, ds=f, act='identity') -%}
ACTIVATE.QUANTIZE {{ act }} {{ ds }} {{ q }} {{ base }} {{ index }}
{%- endmacro %}
{% macro next_weight() -%}
LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1
{%- endmacro %}
{% macro mac(advance=true) -%}
MULT.RC.VE LR0 LR3 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; {{ next_weight() }}{% if advance %} ; INC LR3 1{% endif %}
{%- endmacro %}

    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
{% for i in range(5) %}
    {% if i %}INC LR1 1 ; {% endif %}LD.LUT {{ i }} CR0 LR1 ;;
{% endfor %}
    SET LR12 CR1 ; SET LR13 CR0 ; SET LR9 CR0 ;;
    INC LR12 1 ; INC LR13 128 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ;;
tile:
    {{ vec('ADD.FIRST', qi, 'CR0') }} ; SET LR2 LR8 ; SET LR7 {{ cr.krows }} ;;
    BEQ LR15 CR0 chunk ;;
    BEQ LR15 LR12 chunk ;;
    LD.MULT R0 LR9 {{ cr.partial }} ; SET LR1 LR9 ;;
    INC LR1 1 ;;
    {{ vec() }} ; LD.MULT R0 LR1 {{ cr.partial }} ;;
    {{ vec() }} ;;
chunk:
    LD.MULT R0 LR2 {{ cr.in0 }} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane:
    {{ mac() }} ; BLT.S LR3 {{ cr.last_lane }} lane ;;
    {{ mac() }} ; DEC LR7 1 ;;
    INC LR2 1 ; BNE LR7 CR0 chunk ;;
    BLT.S LR15 LR12 final_chunk ;;
    {{ put(cr.partial, 'LR9') }} ;;
    LD.MULT R0 LR9 {{ cr.partial }} ;;
    {{ vec('SUB') }} ; INC LR9 1 ; {{ put(cr.partial, 'LR9') }} ; INC LR6 1 ;;
    INC LR9 1 ; BLT.S LR6 {{ cr.tiles }} tile ;;
    ADD LR8 LR8 {{ cr.krows }} ; DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    HALT ;;

final_chunk:
{% if s0_bias %}
    SET LR1 {{ cr.tiles }} ;;
    ADD LR1 LR1 {{ cr.tiles }} ;;
    ADD LR1 LR1 {{ cr.tiles }} ;;
    ADD LR1 LR1 LR6 ; LD.MULT R0 LR6 {{ cr.coeff }} ;;
    INC LR1 4 ; {{ vec() }} ; LD.MULT R0 LR1 {{ cr.coeff }} ;;
    {{ vec() }} ;;
{% endif %}
    LD.MULT.CYCLIC LR5 {{ cr.in1 }} LR13 ;;
    MULT.RC.VE LR13 CR1 0 LR0 {{ f }} {{ qr }} ; ACC.ADD ; {{ put(cr.tmp, 'LR6') }} ; INC LR5 1 ; INC LR9 2 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ; ADD LR1 LR6 {{ cr.tiles }} ;;
    {{ vec('SUB') }} ; {{ put(cr.tmp, 'LR1') }} ;;
    INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} tile ;;

{# Reduce the residual row. Keep the mean in two scalar pieces. #}
    SET LR6 CR0 ; SET LR10 {{ cr.tiles }} ;;
    {{ vec('ADD.FIRST', qi, 'CR0') }} ; ADD LR10 LR10 {{ cr.tiles }} ;;
sum:
    LD.MULT R0 LR6 {{ cr.tmp }} ; ADD LR1 LR6 {{ cr.tiles }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR0 {{ f }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} sum ;;
    {{ put(cr.tmp, 'LR10', qi, one) }} ;;
{% macro scalar_pair() %}
    {{ put(cr.tmp, 'LR10', qi, one) }} ; SET LR1 LR10 ;;
    LD.MULT R0 LR10 {{ cr.tmp }} ; INC LR1 1 ;;
    {{ scalar('LR0','SUB') }} ; {{ put(cr.tmp, 'LR1', qi, one) }} ;;
{% endmacro %}
{% macro average() %}
    {{ scalar_pair() }}
    ADD LR11 LR10 {{ cr.tiles }} ; LD.MULT.CYCLIC LR10 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR11 {{ cr.coeff }} ; SET LR1 CR1 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
    SET LR7 LR10 ;;
    INC LR7 1 ; MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VE LR0 LR1 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
{% endmacro %}
    {{ average() }}
    {{ scalar_pair() }}
    LD.MULT R1 LR10 {{ cr.tmp }} ; SET LR6 CR0 ;;
    INC LR10 1 ;;
center:
    LD.MULT R0 LR6 {{ cr.tmp }} ; ADD LR1 LR6 {{ cr.tiles }} ;;
    {{ vec('ADD.FIRST') }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {{ vec() }} ;;
    {{ scalar('LR13','SUB') }} ; LD.MULT R1 LR10 {{ cr.tmp }} ;;
    {{ scalar('LR13','SUB') }} ; {{ put(cr.tmp, 'LR6') }} ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ; DEC LR10 1 ;;
    {{ vec('SUB') }} ; {{ put(cr.tmp, 'LR1') }} ; INC LR6 1 ; LD.MULT R1 LR10 {{ cr.tmp }} ;;
    INC LR10 1 ; BLT.S LR6 {{ cr.tiles }} center ;;

    SET LR6 CR0 ; DEC LR10 1 ; {{ vec('ADD.FIRST', qi, 'CR0') }} ;;
variance:
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ; ADD LR1 LR6 {{ cr.tiles }} ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR0 {{ f }} ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    {% for i in range(2) %}
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR0 {{ f }}{% if loop.last %} ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0{% endif %} ;;
    {% endfor %}
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qi }} ; AGG.SUM LR0 {{ f }} ; INC LR6 1 ;;
    BLT.S LR6 {{ cr.tiles }} variance ;;
    {{ average() }}
    INC LR11 1 ;;
    LD.MULT R0 LR11 {{ cr.coeff }} ;;
    SET LR7 LR10 ; {{ vec() }} ;;
    INC LR7 2 ; {{ put(cr.tmp, 'LR7', qi, one, 'rsqrt') }} ;;
    {{ scalar_pair() }}
    {# Newton refinement: r + (1 - v*r*r) * (r/2). #}
    LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    MULT.RC.VS LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; SET LR6 LR10 ;;
    INC LR6 3 ; {{ put(cr.tmp, 'LR6', qi, one) }} ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {{ scalar('LR0','SUB') }} ; INC LR6 1 ; {{ put(cr.tmp, 'LR6', qi, one) }} ;;
    SET LR2 LR10 ; SET LR3 LR13 ;;
    INC LR3 128 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR13 ;;
    INC LR2 1 ; LD.MULT.CYCLIC LR2 {{ cr.tmp }} LR3 ;;
    INC LR11 2 ; LD.MULT R0 LR11 {{ cr.coeff }} ;;
    {# Start at 0.5; subtract v*r*r/2 using the exact power-of-two scaling of r² pieces. #}
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
    {{ put(cr.tmp, 'LR6', qi, one) }} ;;
    DEC LR6 1 ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
    {{ put(cr.tmp, 'LR6', qi, one) }} ;;
    {{ vec('ADD.FIRST') }} ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {% for i in range(2) %}
    MULT.RC.VE LR13 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.SUB ;;
    MULT.RC.VE LR3 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.SUB{% if not loop.last %} ; INC LR6 1 ; LD.MULT R0 LR6 {{ cr.tmp }}{% endif %} ;;
    {% endfor %}
    {{ put(cr.tmp, 'LR6', qi, one) }} ; LD.MULT.CYCLIC LR7 {{ cr.tmp }} LR0 ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VE LR0 LR0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; {{ put(cr.tmp, 'LR6', qi, one) }} ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {{ scalar('LR0', 'ADD.FIRST') }} ; {{ put(cr.tmp, 'LR6') }} ;;
    LD.MULT R1 LR7 {{ cr.tmp }} ; SUB LR11 LR5 {{ cr.tiles }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR3 ;;
    SET LR6 CR0 ;;

affine:
    ADD LR1 LR6 {{ cr.tiles }} ; LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR0 ;;
    MULT.RC.VE LR0 LR13 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR1 {{ cr.tmp }} ;;
    MULT.RC.VV LR3 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; {{ put(cr.tmp, 'LR6') }} ;;
    LD.MULT R0 LR6 {{ cr.tmp }} ;;
    {{ vec('SUB') }} ; {{ put(cr.tmp, 'LR1') }} ;;
    LD.MULT.CYCLIC LR6 {{ cr.tmp }} LR0 ;;
    LD.MULT.CYCLIC LR1 {{ cr.tmp }} LR13 ;;
    LD.MULT R0 LR1 {{ cr.coeff }} ; ADD LR2 LR1 {{ cr.tiles }} ;;
    ADD LR4 LR2 {{ cr.tiles }} ; MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD.FIRST ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
    INC LR4 4 ;;
    ADD LR4 LR4 {{ cr.tiles }} ;;
    LD.MULT R0 LR4 {{ cr.coeff }} ; ADD LR7 LR4 {{ cr.tiles }} ;;
    MULT.RC.VV LR0 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ;;
    MULT.RC.VV LR13 R0 0 LR0 {{ f }} {{ qi }} ; ACC.ADD ; LD.MULT R0 LR2 {{ cr.coeff }} ;;
    {{ vec() }} ; LD.MULT R0 LR7 {{ cr.coeff }} ;;
    {{ vec() }} ; {{ put(cr.out0, 'LR11', qo, f, act_out0 | default('identity')) }} ; INC LR6 1 ;;
    INC LR11 1 ; BLT.S LR6 {{ cr.tiles }} affine ;;
    ADD LR8 LR8 {{ cr.krows }} ; DEC LR14 1 ;;
    BNE LR14 CR0 row ;;
    HALT ;;
