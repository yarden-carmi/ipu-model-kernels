{% set iq = cr.qf_in0 ~ '.L' %}
{% set oq = cr.qf_out0 ~ '.L' %}
{% set f = cr.body ~ '.L' %}
{% set blocks = k // 128 %}
{% set rem = k % 128 %}
{% macro product(first=false) %}
    MULT.RC.VE LR0 LR3 0 LR0 {{f}} {{iq}} ; ACC.ADD{% if first %}.FIRST{% endif %} ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ; SUB LR2 LR2 {{cr.pitch}} ; INC LR3 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR8 CR0 ;;
    DEC LR5 1 ; SET LR10 {{cr.batches}} ;;
batch:
    SET LR6 CR0 ; SET LR13 {{cr.n}} ;;
channel:
    SET LR11 CR0 ;;
tile:
    ADD LR2 LR8 LR11 ; SET LR4 LR6 ;;
    DEC LR4 1 ; ADD LR2 LR2 {{cr.reverse}} ;;
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ;;
{% if bias %}
    MULT.VE LR0 CR1 0 LR0 {{f}} {{iq}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% else %}
    LD.MULT.CYCLIC LR2 {{cr.in0}} LR0 ;;
{% endif %}
{% if blocks %}
{% if blocks <= 3 and rem == 0 %}
{% for b in range(blocks) %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}{% for j in range(4) %}{{product(not bias and b == 0 and i == 0 and j == 0)}}{% endfor %}{% endfor %}
{% endfor %}
{% else %}
{% if not bias %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}{% for j in range(4) %}{{product(i == 0 and j == 0)}}{% endfor %}{% endfor %}
{% endif %}
{% if bias or blocks > 1 %}
    SET LR9 LR15 ;;
{% if not bias %}    DEC LR9 1 ;;{% endif %}
block:
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}
    {{product()}}{{product()}}{{product()}}{{product()}}
{% endfor %}
    DEC LR9 1 ; BNE LR9 CR1 block ;;
{% endif %}
{% endif %}
{% endif %}
{% if rem %}
    LD.MULT R0 LR4 {{cr.w}} ; INC LR4 1 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
{% for i in range(32) %}
{% for j in range(4) %}{% if i * 4 + j < rem %}{{product(not bias and blocks == 0 and i == 0 and j == 0)}}{% endif %}{% endfor %}
{% endfor %}
{% endif %}
    INC LR5 1 ; INC LR11 1 ; BNE LR11 {{cr.tlast}} full ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{oq}} {{cr.out0}} LR5 ; ADD LR6 LR4 CR1 ; DEC LR13 1 ; BNE LR13 CR1 channel ;;
    ADD LR8 LR8 LR14 ; DEC LR10 1 ; BNE LR10 CR1 batch ;;
    HALT ;;
full:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{f}} {{oq}} {{cr.out0}} LR5 ; B tile ;;
