{% set chunks = s0_k // 128 %}
{% set rem = in1_d1 % 128 %}
{% macro dot(i, stride, branch='') %}
    MULT.RC.VV LR{{8+i}} R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR7 {{cr.full}}.L {% if stride %}; LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 {{stride}}{% endif %} {% if i == 0 %}; INC LR7 1{% endif %} {{branch}} ;;
{% endmacro %}
{% macro sweep(tag, start, count) %}
    SET LR6 LR5 ; SET LR7 CR0 ; SET LR14 {{cr.slot}} ;;
    DEC LR7 1 ; {% if start %}INC LR6 {{start-1}}{% else %}DEC LR6 1{% endif %} ;;
{% if rem %}
    BNE LR15 CR1 {{tag}}_full_limit ;;
    SET LR14 CR0 ;;
    INC LR14 {{rem}} ;;
{{tag}}_full_limit:
{% endif %}
    DEC LR14 {{3 if count == 1 else 2}} ;;
{% for i in range(count) %}
    LD.MULT.CYCLIC LR3 {{cr.w}} LR{{8+i}} ; INC LR3 1 ;;
{% endfor %}
    LD.MULT R0 LR6 {{cr.in0}} ; INC LR6 1 {% if rem == 1 %}; BEQ LR15 CR1 {{tag}}_drain{% endif %} ;;
{{tag}}_position:
{% for i in range(count) %}
    {{dot(i, chunks-count+1 if i == count-1 else 1, '; BLT.S LR7 LR14 ' ~ tag ~ '_position' if i == count-1 else '')}}
{% endfor %}
{{tag}}_drain:
{% for i in range(count) %}
    {{dot(i, 1 if i < count-1 else 0)}}
{% endfor %}
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR5 CR0 ;;
    SET LR8 CR0 ;;
{% if chunks > 1 %}
    SET LR9 {{cr.slot}} ;;
{% endif %}
{% for i in range(2, [chunks,4] | min) %}
    ADD LR{{8+i}} LR{{7+i}} {{cr.slot}} ;;
{% endfor %}
batch:
    SET LR15 {{cr.blocks}} ;;
tile:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR4 LR1 ;;
    DEC LR3 1 ; SUB LR4 LR4 {{cr.blocks}} ;;
channel:
    LD.MULT R0 LR4 {{cr.in1}} ; ADD LR4 LR4 {{cr.blocks}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR3 {{cr.w}} ; INC LR3 1 ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD ;;
    {{sweep('first', 0, [chunks,4] | min)}}
{% if chunks > 4 %}
    {{sweep('second', 4, chunks-4)}}
{% endif %}
{% if rem %}
    BEQ LR15 CR1 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 {% if rem %}; B advance{% endif %} ;;
{% if rem %}
store_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR4 ;;
{% endif %}
advance:
    INC LR2 1 ;;
    BNE LR2 {{cr.s0_n}} channel ;;
    INC LR6 1 ; INC LR1 1 ; DEC LR15 1 ;;
    SET LR5 LR6 ; BNE LR15 CR0 tile ;;
    BLT.S LR1 {{cr.total_rows}} batch_test ;;
    HALT ;;
batch_test:
    INC LR4 1 ;;
    SET LR1 LR4 ; BLT.S LR4 {{cr.total_rows}} batch ;;
    HALT ;;
