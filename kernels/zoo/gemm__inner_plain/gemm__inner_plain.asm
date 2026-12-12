{# Keep the broadcast-N accumulation, selecting K lanes from each input row. #}
{% macro number(r, x) %}
    SET {{r}} CR0 ;;
{% if x <= 381 %}
{% for i in range((x + 126) // 127) %}
    INC {{r}} {{ [127, x - 127 * i] | min }} ;;
{% endfor %}
{% else %}
{% for bit in range(x.bit_length()-1, -1, -1) %}
    {% if not loop.first %}ADD {{r}} {{r}} {{r}} ;;{% endif %}{% if (x // 2**bit) % 2 %} INC {{r}} 1 ;;{% endif %}
{% endfor %}
{% endif %}
{% endmacro %}
{% set full = cr.store_ds ~ '.L' %}
{% set tail = cr.store_ds ~ '.H' %}
{% set short = k % 128 == 0 and 0 < n % 128 <= 96 %}
{% macro feature_mac(first=false, scalar='LR3') %}
    MULT.RC.VE LR0 {{scalar}} 0 LR0 {{full}} {{cr.qf_in0}}.L ; ACC.ADD{% if first %}.FIRST{% endif %}
{%- endmacro %}
{% macro chunk(count, label, limit='LR10', last='LR11', next_chunk=false) %}
    LD.MULT R0 LR2 {{cr.in0}} ; SET LR3 CR0 ; INC LR2 1 ;;
    LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1{% if count > 1 %} ; DEC LR3 1{% endif %} ;;
{% if count > 1 %}
{{label}}:
    {{feature_mac()}} ; INC LR3 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ; BLT.S LR3 {{limit}} {{label}} ;;
    {{ feature_mac(scalar=last) }}{% if next_chunk %} ; DEC LR6 1 ; BNE LR6 CR1 full_chunk{% endif %} ;;
{% else %}
    {{feature_mac()}} ;;
{% endif %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR8 CR0 ;;
    DEC LR1 1 ; DEC LR8 1 ;;
    {{number('LR9', m)}}
{% if k >= 128 %}
    SET LR10 CR0 ; SET LR11 CR0 ;;
    INC LR10 125 ; INC LR11 127 ;;
    {{number('LR5', k // 128)}}
{% endif %}
{% if k % 128 > 1 %}
    SET LR12 CR0 ; SET LR13 CR0 ;;
    INC LR12 {{k % 128 - 1}} ; INC LR13 {{k % 128 - 1}} ;;
    DEC LR12 2 ;;
{% endif %}
{% if short %}
    SET LR12 CR0 ; SET LR13 CR0 ; SET LR14 CR0 ;;
    INC LR12 {{n % 128 - 1}} ; INC LR13 2 ;;
    DEC LR12 2 ; DEC LR14 1 ;;
{% endif %}
row:
    SET LR4 CR0 ; SET LR7 LR15 ;;
    DEC LR4 1{% if short %} ; BEQ LR15 CR1 dot_tile{% endif %} ;;
tile:
    SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    {{feature_mac(true, 'CR1')}}{% if k >= 128 %} ; SET LR6 LR5{% endif %} ;;
{% if k >= 128 %}
full_chunk:
    {{chunk(128, 'full_lane', next_chunk=true)}}
{% endif %}
{% if k % 128 %}
    {{chunk(k % 128, 'tail_lane', 'LR12', 'LR13')}}
{% endif %}
{% if short %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR7 1 ; BNE LR7 LR13 tile ;;
dot_tile:
    SET LR2 LR8 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
    {{feature_mac(true, 'CR1')}} ; LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; SET LR6 LR5 ;;
dot_chunk:
    SET LR3 {{ 'LR14' if n % 128 > 1 else 'CR0' }} ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; INC LR4 1 ;;
{% if n % 128 > 1 %}
dot_lane:
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{cr.qf_in0}}.L ; AGG.SUM LR3 {{full}} ; INC LR3 1 ; INC LR4 1 ; LD.MULT.CYCLIC LR4 {{cr.w}} LR0 ; BLT.S LR3 LR12 dot_lane ;;
{% endif %}
    MULT.RC.VV LR0 R0 0 LR0 {{full}} {{cr.qf_in0}}.L ; AGG.SUM LR3 {{full}}{% if n % 128 > 1 %} ; INC LR3 1{% endif %} ; DEC LR6 1 ; BEQ LR6 CR1 last_tile ;;
    LD.MULT R0 LR2 {{cr.in0}} ; INC LR2 1 ; B dot_chunk ;;
{% else %}
    DEC LR7 1 ; BEQ LR7 CR1 last_tile ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{full}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; B tile ;;
{% endif %}
last_tile:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{tail}} {{cr.qf_out0}}.L {{cr.out0}} LR1 ; INC LR1 1 ; DEC LR9 1 ;;
    SET LR8 LR2 ; BNE LR9 CR0 row ;;
{% macro append(id, tokens, heads, start, src, dst, qi, qo, act) %}
    {{number('LR6', tokens // 2)}}
    {{number('LR7', heads)}}
    {{number('LR10', start // 128)}}
    {{number('LR11', start % 128)}}
    {{number('LR12', 64)}}
    {{number('LR14', heads - 1)}}
    SET LR1 CR0 ; SET LR8 CR0 ; SET LR13 CR0 ;;
    DEC LR1 1 ; INC LR13 2 ;;
{{id}}_head:
    SET LR2 LR8 ; SET LR9 LR6 ;;
    LD.MULT.CYCLIC LR2 {{src}} LR0 ;;
{% if tokens > 1 %}
{{id}}_pair:
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}}.L ; ACC.STRIDE 64 off on LR0 ; ADD LR2 LR2 LR7 ; LD.MULT.CYCLIC LR2 {{src}} LR0 ;;
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}}.L ; ACC.STRIDE 64 off on LR13 ; ADD LR2 LR2 LR7 ; LD.MULT.CYCLIC LR2 {{src}} LR0 ; INC LR1 1 ; DEC LR9 1 ; ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}}.L {{dst}} LR1 ; BNE LR9 CR1 {{id}}_pair ;;
{% endif %}
    MULT.RC.VE LR0 CR1 0 LR0 {{full}} {{qi}}.L ; ACC.STRIDE 64 off on LR0 ; LD.MULT.CYCLIC LR10 {{cr.out0}} LR0 ;;
    MULT.RC.VE LR11 CR1 0 LR0 {{full}} {{cr.qf_out0}}.L ; ACC.STRIDE 64 off on LR13 ; INC LR1 1 ; ACTIVATE.QUANTIZE {{act}} {{full}} {{qo}}.L {{dst}} LR1 ;;
    INC LR8 1 ; BEQ LR8 LR14 {{id}}_done ;;
    SUB LR11 LR12 LR11 ; BEQ LR11 CR0 {{id}}_head ;;
    INC LR10 1 ; B {{id}}_head ;;
{{id}}_done:
{% endmacro %}
{% if in1_d3 == 64 and in1_d2 % 2 == 1 %}
    {{append('key', in1_d2, in1_d1, n // 3, cr.in1, cr.out1, cr.qf_in1, cr.qf_out1, act_out1 | default('identity'))}}
{% endif %}
{% if in2_d3 == 64 and in2_d2 % 2 == 1 %}
    {{append('value', in2_d2, in2_d1, 2 * (n // 3), cr.in2, cr.out2, cr.qf_in2, cr.qf_out2, act_out2 | default('identity'))}}
{% endif %}
    HALT ;;
