{# Keep the seed's batch, query and output-tile walks. Broadcast a query
   feature directly from its packed M-lane row instead of staging a query. #}
{% set split = in0_d2 % k != 0 %}
{% set aligned = not split and apack <= 32 and k % apack == 0 %}
{% set rewind = (in0_d2 // apack) * arows %}
{% macro constant(reg, value) %}
    SET {{reg}} CR0 ;;
    {% if value >= 256 %}
    {{constant_nonzero(reg, value // 256)}}
    {% for i in range(8) %} ADD {{reg}} {{reg}} {{reg}} ;; {% endfor %}
    {% endif %}
    {% if value % 256 %} INC {{reg}} {{value % 256}} ;; {% endif %}
{% endmacro %}
{% macro constant_nonzero(reg, value) %}
    {% if value >= 256 %}
    {{constant_nonzero(reg, value // 256)}}
    {% for i in range(8) %} ADD {{reg}} {{reg}} {{reg}} ;; {% endfor %}
    {% endif %}
    {% if value % 256 %} INC {{reg}} {{value % 256}} ;; {% endif %}
{% endmacro %}
{% macro mac(first=false) -%}
    MULT.RC.VE LR0 LR10 0 LR0 {{cr.dsout}}.L {{cr.qf_in0}}.L ; ACC.ADD{{'.FIRST' if first else ''}} ;
{%- endmacro %}
{% macro fetch() -%}
    LD.MULT.CYCLIC LR9 {{cr.in1}} LR0 ;
{%- endmacro %}
{% macro store(half) -%}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.dsout}}.{{half}} {{cr.qf_out0}}.L {{cr.out0}} LR4 ;
{%- endmacro %}
{% macro group(first=false, more=false, target='') %}
{% if not first %}
    SET LR10 LR2 ; {{fetch()}} ADD LR9 LR9 {{cr.btile}} ; {% if more %}ADD LR8 LR8 {{cr.arows}} ;{% endif %} ;;
{% endif %}
{% for j in range(apack) %}
    {{mac(first and loop.first)}}
    {% if loop.first and first %} INC LR10 128 ;
    {% elif not loop.first %} ADD LR10 LR10 {{cr.width_span}}.L ;{% endif %}
    {% if not loop.last %} {{fetch()}} ADD LR9 LR9 {{cr.btile}} ;
    {% elif more %} LD.MULT R0 LR8 {{cr.in0}} ; {% if first %}ADD LR8 LR8 {{cr.arows}} ;{% endif %} DEC LR11 {{apack}} ; BGT.S LR11 LR12 {{target}} ;
    {% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro next_lane(ptr, lane, tmp, tag) %}
    INC {{lane}} 1 ; SUB {{ptr}} {{ptr}} {{tmp}} ;;
{% if in0_d0 > 1 %}
    {{constant(tmp, in0_d1)}}
    BLT.S {{lane}} {{tmp}} {{tag}}_same_plane ;;
    {{constant(tmp, (in0_d2 + apack - 1)//apack * arows - (arows-1))}}
    ADD {{ptr}} {{ptr}} {{tmp}} ; SET {{lane}} CR0 ; B {{tag}}_lane_ready ;;
{{tag}}_same_plane:
{% endif %}
{% if in0_d1 > 128 %}
    SET {{tmp}} {{lane}} ;;
    INC.MODP2 {{tmp}} CR0 7 ;;
    BNE {{tmp}} CR0 {{tag}}_lane_ready ;;
    INC {{ptr}} 1 ;;
{% endif %}
{{tag}}_lane_ready:
{% endmacro %}

    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; SET LR13 CR0 ;;
    DEC LR4 1 ;;
{% if aligned and k > apack %}
    SET LR12 CR0 ;;
    INC LR12 {{2 * apack}} ;;
{% endif %}
batch:
    SET LR6 CR0 ;;
row:
    SET LR7 CR0 ; {% if aligned %}LD.MULT R1 LR1 {{cr.in0}} ;{% endif %} ;;
tile:
    ADD LR9 LR3 LR7 ; SET LR11 {{cr.k}} ; SET LR8 LR1 ; {% if aligned %}{{fetch()}}{% endif %} ;;
    {% if aligned %}SET LR10 LR2 ;;{% else %}LD.MULT R0 LR8 {{cr.in0}} ;;{% endif %}
{% if aligned %}
    {% if k == apack %}
        {{group(true)}}
    {% else %}
        {{group(true, true, 'middle')}}
        B last_group ;;
middle:
        {{group(false, true, 'middle')}}
last_group:
        {{group()}}
    {% endif %}
{% elif split %}
    SET LR12 LR15 ; SET LR14 LR13 ; ADD LR10 LR2 LR13 ; {{fetch()}} ;;
    {% if in0_d1 > 128 %}INC.MODP2 LR10 CR0 7 ;;{% endif %}
    {{mac(true)}} DEC LR11 1 ;;
split_next:
    DEC LR12 1 ; BEQ LR12 CR1 split_lane ;;
    ADD LR10 LR10 {{cr.width_span}}.L ;;
    BLT.S LR10 {{cr.width_span}}.H split_ready ;;
    SUB LR10 LR10 {{cr.width_span}}.H ; ADD LR8 LR8 {{cr.arows}} ; B split_reload ;;
split_lane:
    {# Current group is floor((d2-1)/pack), not the next group. #}
    {{constant('LR10', ((in0_d2 - 1)//apack)*arows)}}
    {{next_lane('LR8','LR14','LR10','split')}}
    {{constant('LR12', in0_d2)}}
    SET LR10 LR14 ;;
    {% if in0_d1 > 128 %}INC.MODP2 LR10 CR0 7 ;;{% endif %}
split_reload:
    BEQ LR11 CR0 split_commit ;;
    LD.MULT R0 LR8 {{cr.in0}} ;;
split_ready:
    BEQ LR11 CR0 split_commit ;;
    ADD LR9 LR9 {{cr.btile}} ; {{fetch()}} ;;
    {{mac()}} DEC LR11 1 ; B split_next ;;
split_commit:
    BLT.S LR7 {{cr.out_tiles}} store_tile ;;
    SET LR1 LR8 ; SET LR15 LR12 ; SET LR13 LR14 ;;
    {% if in0_d1 <= 128 %}SUB LR2 LR10 LR14 ;;{% endif %}
{% else %}
    SET LR12 LR2 ; ADD LR10 LR2 LR13 ; {{fetch()}} ;;
    {{mac(true)}} DEC LR11 1 ; BEQ LR11 CR1 store_tile ;;
advance_feature:
    ADD LR12 LR12 {{cr.width_span}}.L ; ADD LR9 LR9 {{cr.btile}} ;;
    BLT.S LR12 {{cr.width_span}}.H feature ;;
    ADD LR8 LR8 {{cr.arows}} ; SET LR12 CR0 ; LD.MULT R0 LR8 {{cr.in0}} ;;
feature:
    ADD LR10 LR12 LR13 ; {{fetch()}} ;;
    {{mac()}} DEC LR11 1 ; BNE LR11 CR1 advance_feature ;;
{% endif %}
store_tile:
    INC LR7 1 ; BGE.S LR7 {{cr.out_tiles}} tail ;;
    {{store('L')}} INC LR4 1 ; B tile ;;
tail:
    {{store('H')}} INC LR4 1 ; INC LR6 1 ;;
    BGE.S LR6 {{cr.m}} end_head ;;
{% if split %}
    B row ;;
{% else %}
next_query:
    SUB LR15 LR15 {{cr.k}} ; ADD LR1 LR1 LR14 ;;
{% for j in range(k % apack) if k % apack <= 32 %}
    ADD LR2 LR2 {{cr.width_span}}.L ;;
{% endfor %}
{% if k % apack > 32 %}
    SET LR10 CR0 ;;
    INC LR10 {{k % apack}} ;;
head_slot:
    ADD LR2 LR2 {{cr.width_span}}.L ; DEC LR10 1 ; BNE LR10 CR1 head_slot ;;
{% endif %}
{% if k % apack %}
    BLT.S LR2 {{cr.width_span}}.H check_lane ;;
    SUB LR2 LR2 {{cr.width_span}}.H ; ADD LR1 LR1 {{cr.arows}} ;;
{% endif %}
check_lane:
    BNE LR15 CR0 row ;;
    {{constant('LR15', in0_d2)}}
    {# LR1 is the next group, unless the preceding storage lane ended in
       a partially filled group. Rewind to the current lane block. #}
    {{constant('LR10', rewind)}}
    {{next_lane('LR1','LR13','LR10','aligned')}}
{% if in0_d1 > 128 %}
    SET LR2 LR13 ;;
    INC.MODP2 LR2 CR0 7 ;;
{% elif aligned %}
    SET LR2 LR13 ;;
{% else %}
    SET LR2 CR0 ;;
{% endif %}
    B row ;;
{% endif %}
end_head:
    DEC LR5 1 ; BEQ LR5 CR1 done ;;
    ADD LR3 LR3 {{cr.bstep}} ; SET LR6 CR0 ; B {{'row' if split else 'next_query'}} ;;
done:
    HALT ;;
