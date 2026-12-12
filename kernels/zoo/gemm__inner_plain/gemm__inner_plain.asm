{% set chunks = (s0_k + 127) // 128 %}
{% set full = cr.desc ~ '.L' %}
{% set tail = cr.desc ~ '.H' %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set rq = cr.qf_in1 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% macro integer(reg, value) %}
    SET {{reg}} CR0 ;;
{% for bit in range(value.bit_length()-1,-1,-1) %}
{% if not loop.first %}    ADD {{reg}} {{reg}} {{reg}} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{reg}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro residual(width, tag) %}
    SET LR7 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{width-1}} ;;
{% if in1_d1 % 128 %}
    SUB LR8 LR13 {{cr.res_lane}} ; SET LR11 {{cr.res_step}} ;;
    INC LR11 1 ;;
{% endif %}
res_{{tag}}:
    LD.MULT R0 LR10 {{cr.in1}} ;;
    MULT.EE LR0 CR1 0 LR12 {{cr.single}}.L {{rq}} ; AGG.SUM LR7 {{cr.single}}.L{% if in1_d1 % 128 %} ; BGE.S LR0 LR8 res_carry_{{tag}}{% endif %} ;;
    ADD LR10 LR10 {{cr.res_step}} ; ADD LR0 LR0 {{cr.res_lane}} ; INC LR7 1 ; BLT.S LR7 LR9 res_{{tag}} ;;
{% if in1_d1 % 128 %}
    B res_done_{{tag}} ;;
res_carry_{{tag}}:
    ADD LR10 LR10 LR11 ; SUB LR0 LR0 LR8 ; INC LR7 1 ; BLT.S LR7 LR9 res_{{tag}} ;;
res_done_{{tag}}:
{% endif %}
{% endmacro %}
{% macro dots(count, prefetch, branch='') %}
{% for i in range(count) %}
    MULT.RC.VV LR{{12+i}} R0 0 LR12 {{full}} {{iq}} ; AGG.SUM LR7 {{full}}{% if i == 0 %} ; INC LR7 1{% endif %}{% if not loop.last or prefetch %} ; LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1{% endif %}{% if loop.last %}{{branch}}{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro block(count, tag, width) %}
{% for i in range(count) %}
    LD.MULT.CYCLIC LR5 {{cr.in0}} LR{{12+i}} ; INC LR5 1 ;;
{% endfor %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR7 CR0 ;;
    DEC LR7 1 ;;
{% if width > 1 %}
dot_{{tag}}:
    {{dots(count, true, ' ; BLT.S LR7 LR9 dot_' ~ tag)}}
{% endif %}
    {{dots(count, false)}}
{% endmacro %}
{% macro group(width, ds, tag) %}
    SET LR5 LR2 ; SET LR9 CR0 ; SET LR8 CR0 ;;
    INC LR9 {{ [0,width-2]|max }} ;;
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
    MULT.VE LR12 CR1 0 LR12 {{full}} {{iq}} ; ACC.ADD.FIRST ;;
{% if chunks // 4 %}
k_{{tag}}:
    {{block(4, tag ~ '_quad', width)}}
    INC LR8 1 ; BLT.S LR8 {{cr.quads}} k_{{tag}} ;;
{% endif %}
{% if chunks % 4 %}
    {{block(chunks % 4, tag ~ '_rem', width)}}
{% endif %}
    {{residual(width, tag)}}
    ACTIVATE.QUANTIZE {{act_out0|default('identity')}} {{ds}} {{oq}} {{cr.out0}} LR1 ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR13 128 ;;
    ADD LR14 LR13 LR13 ;;
    ADD LR15 LR14 LR13 ;;
    DEC LR2 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ;;
    DEC LR4 1 ;;
    SET LR0 LR3 ; SET LR10 CR0 ;;
{% if in1_d0 > 1 %}
    {{integer('LR8', in1_d1)}}
    {{integer('LR9', (in1_d1*in1_d2+127)//128)}}
res_batch:
    BLT.S LR0 LR8 res_row ;;
    SUB LR0 LR0 LR8 ; ADD LR10 LR10 LR9 ; B res_batch ;;
{% endif %}
res_row:
    BLT.S LR0 LR13 res_ready ;;
    SUB LR0 LR0 LR13 ; INC LR10 1 ; B res_row ;;
res_ready:
    SET LR6 CR0 ;;
{% if s0_n // 128 %}
group_full:
    {{group(128, full, 'full')}}
    INC LR6 1 ; BLT.S LR6 {{cr.groups}} group_full ;;
{% endif %}
{% if s0_n % 128 %}
    {{group(s0_n % 128, tail, 'tail')}}
{% endif %}
    SET LR2 LR5 ; INC LR3 1 ; BLT.S LR3 {{cr.last_row}} row ;;
    HALT ;;
