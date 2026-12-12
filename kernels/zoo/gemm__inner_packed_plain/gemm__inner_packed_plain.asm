{% set pack = 128 // in0_d3 %}
{% set pitch = (in0_d2 + pack - 1) // pack %}
{% set qi = cr.qf_in0 ~ '.L' %}
{% set full = cr.full ~ '.L' %}
{% set tail = cr.tail ~ '.L' %}
{% macro block(count, final=false) %}
    LD.MULT R0 LR7 {{cr.w}} ; INC LR7 1 ; SET LR1 CR0 ;;
    DEC LR1 1 ;;
{% for tap in range(count) %}
    MULT.RC.VE LR0 LR1 0 LR0 {{full}} {{qi}} ; ACC.ADD ; INC LR1 1{% if not final or not loop.last %} ; ADD LR6 LR6 {{cr.pitch}} ; LD.MULT.CYCLIC LR6 {{cr.in0}} LR0{% endif %}{% if not final and loop.last %} ; DEC LR14 1 ; BNE LR14 CR1 taps{% endif %} ;;
{% endfor %}
{% endmacro %}
{% macro store(ds) %}
    MULT.VE LR0 CR1 0 LR0 {{ds}} {{cr.qf_in1}}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{ds}} {{cr.qf_out0}}.L {{cr.out0}} LR5 ; INC LR10 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
batch:
    SET LR9 CR0 ; SET LR8 {{cr.s0_n}} ;;
channel:
    SET LR10 LR4 ; SET LR13 {{cr.pitch}} ;;
spatial:
    SET LR6 LR10 ; SET LR7 LR9 ; SET LR14 {{cr.blocks}} ; LD.MULT R0 LR9 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{full}} {{qi}} ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR6 {{cr.in0}} LR0 ;;
{% if s0_k > 32 %}
taps:
    {{block(32)}}
{% endif %}
    {{block((s0_k - 1) % 32 + 1, true)}}
    INC LR5 1 ; LD.MULT R0 LR5 {{cr.in1}} ;;
{% if pitch > 1 and in0_d2 % pack %}
    DEC LR13 1 ;;
    BEQ LR13 CR0 last_row ;;
    {{store(full)}}
    B spatial ;;
last_row:
    {{store(tail)}}
{% else %}
    {{store(tail if pitch == 1 else full)}}
{% if pitch > 1 %}
    DEC LR13 1 ;;
    BNE LR13 CR0 spatial ;;
{% endif %}
{% endif %}
    ADD LR9 LR9 {{cr.w_rows}} ; DEC LR8 1 ; BNE LR8 CR1 channel ;;
    ADD LR4 LR4 {{cr.batch_step}} ; DEC LR12 1 ; BNE LR12 CR1 batch ;;
    HALT ;;
