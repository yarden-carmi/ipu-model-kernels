{% set chunks = (s0_k + 127) // 128 %}
{% set rem = s0_n % 128 %}
{% set iq = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set stride = in1_d1 %}
{% macro imm(r, value) %}
    SET {{r}} CR0 ;;
{% for bit in range(value.bit_length()-1, -1, -1) %}
{% if not loop.first %}    ADD {{r}} {{r}} {{r}} ;;{% endif %}
{% if (value // 2**bit) % 2 %}    INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endmacro %}
{% macro mac(i, prefetch, last=false, branch='') %}
    MULT.RC.VV LR{{i}} R0 0 LR0 {{full}} {{iq}} ; AGG.SUM LR12 {{full}}{% if prefetch %} ; LD.MULT R0 LR7 {{cr.w}} ; INC LR7 1{% endif %}{% if last %} ; INC LR12 1{% endif %}{{branch}} ;;
{% endmacro %}
{% macro dots(count, lanes, tag) %}
{% for i in range(count) %}
    LD.MULT.CYCLIC LR9 {{cr.in0}} LR{{i}} ; INC LR9 1{% if loop.first %} ; SET LR12 CR0{% endif %} ;;
{% endfor %}
    LD.MULT R0 LR7 {{cr.w}} ; INC LR7 1 ; DEC LR12 1 ; SET LR13 CR0 ;;
{% if lanes > 1 %}
    INC LR13 {{lanes - 2}} ;;
{% if count == 1 %}    DEC LR13 1 ;;{% endif %}
dot_{{tag}}:
{% for i in range(count) %}
    {{mac(i, true, loop.first, ' ; BLT.S LR12 LR13 dot_' ~ tag if loop.last else '')}}
{% endfor %}
{% endif %}
{% for i in range(count) %}
    {{mac(i, not loop.last, loop.first)}}
{% endfor %}
{% endmacro %}
{# Advance through the flat backing storage of the transposed view.
   Keep the old source lane in LR11 while loading the next source row. #}
{% macro res_mac(src, carry, prefetch, branch='') %}
    MULT.EE {{src}} CR1 0 LR0 {{full}} {{cr.qf_in1}}.L ; AGG.SUM LR12 {{cr.single}}.L ; INC LR12 1{% if stride // 128 + carry %} ; INC LR14 {{stride // 128 + carry}}{% endif %}{% if carry %} ; DEC LR15 {{128 - stride % 128}}{% elif stride % 128 %} ; INC LR15 {{stride % 128}}{% endif %}{% if prefetch %} ; LD.MULT R0 LR14 {{cr.in1}}{% endif %}{{branch}} ;;
{% endmacro %}
{% macro residual(lanes, tag) %}
    SET LR12 CR0 ; SET LR13 CR0 ; LD.MULT R0 LR14 {{cr.in1}} ;;
    DEC LR12 1{% if lanes >= 3 %} ; INC LR13 {{lanes - 3}}{% elif lanes == 2 %} ; DEC LR13 1{% endif %} ;;
{% if stride % 128 %}
    SET LR9 LR1 ;; DEC LR9 {{stride % 128}} ;;
{% endif %}
{% if lanes > 1 %}
residual_{{tag}}:
{% if stride % 128 %}
    SET LR11 LR15 ; BGE.S LR15 LR9 carry_{{tag}} ;;
    {{res_mac('LR11', 0, true, ' ; BLT.S LR12 LR13 residual_' ~ tag)}}
    B drain_{{tag}} ;;
carry_{{tag}}:
    {{res_mac('LR11', 1, true, ' ; BLT.S LR12 LR13 residual_' ~ tag)}}
drain_{{tag}}:
{% else %}
    {{res_mac('LR15', 0, true, ' ; BLT.S LR12 LR13 residual_' ~ tag)}}
{% endif %}
{% endif %}
{% if stride % 128 %}
    SET LR11 LR15 ; BGE.S LR15 LR9 drain_carry_{{tag}} ;;
    {{res_mac('LR11', 0, false, ' ; B end_res_' ~ tag)}}
drain_carry_{{tag}}:
    {{res_mac('LR11', 1, false)}}
end_res_{{tag}}:
{% else %}
    {{res_mac('LR15', 0, false)}}
{% endif %}
{% endmacro %}
{% macro tile(lanes, ds, tag) %}
{% if s0_bias %}
    LD.MULT R0 LR8 {{cr.b}} ; INC LR8 1 ; SET LR9 LR5 ;;
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ;;
{% else %}
    MULT.VE LR0 CR0 0 LR0 {{ds}} {{iq}} ; ACC.ADD.FIRST ; SET LR9 LR5 ;;
{% endif %}
{% if chunks >= 4 %}
    SET LR11 {{cr.k_groups}} ;;
group_{{tag}}:
    {{dots(4, lanes, tag ~ '_four')}}
    DEC LR11 1 ;;
    BNE LR11 CR0 group_{{tag}} ;;
{% endif %}
{% if chunks % 4 %}
    {{dots(chunks % 4, lanes, tag ~ '_rest')}}
{% endif %}
    {{residual(lanes, tag)}}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR6 ; INC LR6 1 ;;
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;; SET LR3 CR0 ;;
    INC LR1 128 ; INC LR2 128 ; INC LR3 128 ;;
    INC LR2 128 ; INC LR3 128 ;;
    INC LR3 128 ; SET LR5 CR0 ;;
    SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    {{imm('LR15', s0_m)}}
    SUB LR15 LR15 LR4 ; SET LR14 CR0 ;;
{% if in1_d0 > 1 %}
    {{imm('LR9', in1_d1)}}
    {{imm('LR11', (in1_d1 * in1_d2 + 127) // 128)}}
batch_seek:
    BLT.S LR15 LR9 batch_ready ;;
    SUB LR15 LR15 LR9 ; ADD LR14 LR14 LR11 ; B batch_seek ;;
batch_ready:
{% endif %}
{% if stride > 128 %}
res_seek:
    BLT.S LR15 LR1 res_ready ;;
    DEC LR15 128 ; INC LR14 1 ; B res_seek ;;
res_ready:
{% endif %}
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR10 {{cr.n_groups}} ;;
    DEC LR7 1 ; DEC LR8 1 ;;
{% if s0_n >= 128 %}
tile_full:
    {{tile(128, full, 'full')}}
    DEC LR10 1 ;;
    BNE LR10 CR0 tile_full ;;
{% endif %}
{% if rem %}
    {{tile(rem, cr.tail ~ '.L', 'tail')}}
{% endif %}
    ADD LR5 LR5 {{cr.chunks}} ; DEC LR4 1 ;;
    BNE LR4 CR0 row ;;
    HALT ;;
