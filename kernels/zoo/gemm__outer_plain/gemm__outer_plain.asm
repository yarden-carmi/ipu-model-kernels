{# Reduce K directly into the lane of the packed output pixel. #}
{% set pack = [1, 128 // out0_d3]|max %}
{% macro dot() %}MULT.RC.VV LR0 R0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM LR2 {{ cr.full }}.L{% endmacro %}
{% macro group(name, width, ds, end) %}
{{ name }}:
    SET LR4 LR8 ; SET LR7 LR6 ; SET LR1 {{ cr.chunks }} ;;
    INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; INC LR4 1 ; LD.MULT R0 LR4 {{ cr.w }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
{{ name }}_chunk:
    INC LR4 1 ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; SET LR3 LR7 ; SET LR2 CR0 ;;
    LD.MULT R0 LR3 {{ cr.in0 }} ; DEC LR2 1 ;;
{% if width > 1 %}
{{ name }}_pixel:
    {{ dot() }} ; INC LR2 1 ; ADD LR3 LR3 {{ cr.chunks }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR2 {{ end }} {{ name }}_pixel ;;
{% endif %}
    {{ dot() }} ; INC LR2 1 ; INC LR7 1 ; DEC LR1 1 ; BNE LR1 CR1 {{ name }}_chunk ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ ds }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1{% if name == 'wide' %} ; ADD LR6 LR6 {{ cr.group_step }} ; DEC LR12 1 ; BNE LR12 CR1 wide{% endif %} ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR8 CR0 ; SET LR11 LR15 ;;
    DEC LR8 1 ;;
channel:
    SET LR6 LR9 ; SET LR12 {{ cr.groups }} ;;
{% if out0_d2 >= pack %}
    {{ group('wide', pack * out0_d3, cr.wide, cr.wide_end) }}
{% endif %}
{% if out0_d2 % pack %}
    {{ group('tail', (out0_d2 % pack) * out0_d3, cr.tail, cr.tail_end) }}
{% endif %}
    ADD LR8 LR8 LR13 ; DEC LR11 1 ; BNE LR11 CR1 channel ;;
    ADD LR9 LR9 {{ cr.batch_step }} ; DEC LR14 1 ; BNE LR14 CR1 batch ;;
    HALT ;;
