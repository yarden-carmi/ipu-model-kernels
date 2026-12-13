    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR11 CR0 ;;
batch:
    SET LR10 CR0 ; SET LR3 CR0 ;;
channel:
    SET LR4 LR3 ; SET LR5 LR2 ; SET LR9 CR0 ;;
spatial:
    BLT.S LR4 {{ cr.height }} normalized ;;
normalize:
    SUB LR4 LR4 {{ cr.height }} ; ADD LR5 LR5 {{ cr.plane_rows }} ;;
    BGE.S LR4 {{ cr.height }} normalize ;;
normalized:
    SET LR8 LR4 ; SET LR7 LR5 ;;
    BLT.S LR8 LR12 chunked ;;
chunk:
    SUB LR8 LR8 LR12 ; INC LR7 1 ;;
    BGE.S LR8 LR12 chunk ;;
chunked:
    SET LR6 CR0 ; LD.MULT R0 LR7 {{ cr.in0 }} ;;
    DEC LR6 1 ;;
{% macro element(prefetch, branch=false) %}
    MULT.EE LR8 CR1 0 LR0 {{ cr.mask }}.H {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR6 {{ cr.mask }}.H ; INC LR6 1 ; LD.MULT R0 LR7 {{ cr.in1 }} ;;
    MULT.EE LR8 {{ cr.neg_one }} 0 LR0 {{ cr.mask }}.H {{ cr.qf_in1 }}.L ; AGG.SUM LR6 {{ cr.mask }}.H {% if prefetch %}; ADD LR7 LR7 LR13 ; LD.MULT R0 LR7 {{ cr.in0 }}{% if branch %} ; BLT.S LR6 {{ cr.width_fast }} column{% endif %}{% endif %} ;;
{% endmacro %}
{% if out0_d3 <= 32 %}
{% for i in range(out0_d3 - 1) %}
    {{ element(true) }}
{% endfor %}
{% else %}
column:
    {{ element(true, true) }}
{% endif %}
    {{ element(false) }}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.mask }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    ADD LR4 LR4 {{ cr.channels }} ; INC LR9 1 ; INC LR1 1 ;;
    BLT.S LR9 {{ cr.height }} spatial ;;
    INC LR3 1 ; INC LR10 1 ;;
    BLT.S LR10 {{ cr.channels }} channel ;;
    ADD LR2 LR2 LR15 ; INC LR11 1 ;;
    BLT.S LR11 LR14 batch ;;
    HALT ;;
