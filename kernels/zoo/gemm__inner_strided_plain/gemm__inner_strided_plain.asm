{# The merge view consumes consecutive stored chunks. The residual view
   uses flat offset n*(B*T) + t*B + b, without any staged transpose. #}
{% set stride = in1_d0 * in1_d1 %}
{% set tiles = (s0_n + 127) // 128 %}
{% macro loadw() %}LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% endmacro %}
{% macro gather(prefetch=false, advance=false) -%}
    MULT.EE LR3 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; AGG.SUM LR13 {{cr.one}}.L ; INC LR13 1{% if advance %} ; ADD LR12 LR12 {{cr.res_stride}}{% endif %}{% if prefetch %} ; LD.MULT R0 LR12 {{cr.in1}} ; BLT.S LR13 LR14 gather_next{% endif %} ;;
{%- endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    SET LR1 CR0 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR11 CR0 ; SET LR15 {{cr.rows}} ; DEC LR5 1 ;;
row:
    SET LR4 CR0 ; SET LR6 CR0 ; SET LR10 LR7 ;;
    DEC LR4 1 ; INC LR6 {{tiles}} ;;
    {{loadw()}} ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; {{loadw()}} ; SET LR2 LR8 ;;
{% for h in range(in0_d1) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
lane_{{h}}:
    MULT.RC.VE LR0 LR3 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ; {{loadw()}} ; INC LR3 1 ; BNE LR3 {{cr.last_lane}} lane_{{h}} ;;
{% if not loop.last %}
    INC LR2 1 ;;
{% endif %}
{% endfor %}
    SET LR12 LR10 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    SET LR3 LR11 ; DEC LR13 1 ;;
{% if s0_n % 128 and tiles > 1 %}
    BEQ LR6 CR1 tail_count ;;
    INC LR14 {{125 if stride % 128 == 0 else 127}} ; B gather_start ;;
tail_count:
{% endif %}
    INC LR14 {{(s0_n - 1) % 128}} ;;
{% if stride % 128 == 0 %}
    DEC LR14 2 ;;
{% endif %}
gather_start:
{% if stride % 128 == 0 %}
    LD.MULT R0 LR12 {{cr.in1}} ;;
{% if s0_n % 128 == 1 %}
    BLT.S LR14 LR13 gather_last ;;
{% endif %}
gather_next:
    {{ gather(prefetch=true, advance=true) }}
gather_last:
    {{ gather(advance=true) }}
{% else %}
    SET LR2 CR0 ;;
    INC LR2 128 ;;
gather_next:
    LD.MULT R0 LR12 {{cr.in1}} ;;
    {{ gather(advance=true) }}
    INC LR3 {{stride % 128}} ;;
    BLT.S LR3 LR2 gather_check ;;
    SUB LR3 LR3 LR2 ; INC LR12 1 ;;
gather_check:
    BLT.S LR13 LR14 gather_next ;;
{% endif %}
    DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; SET LR10 LR12 ; B tile ;;
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR5 1 ; DEC LR15 1 ;;
    BEQ LR15 CR0 finish ;;
    INC LR8 {{in0_d1}} ; INC LR9 1 ;;
    BEQ LR9 {{cr.out0_d1}} batch ;;
    INC LR11 {{in1_d0}} ; SET LR14 CR0 ;;
    INC LR14 128 ;;
normalize:
    BLT.S LR11 LR14 row ;;
    SUB LR11 LR11 LR14 ; INC LR7 1 ; B normalize ;;
batch:
    INC LR1 1 ; SET LR7 CR0 ; SET LR9 CR0 ;;
    SET LR11 LR1 ; SET LR14 CR0 ;;
    INC LR14 128 ; B normalize ;;
finish:
    HALT ;;
