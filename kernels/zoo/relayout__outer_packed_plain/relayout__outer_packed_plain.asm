{% if in0_d0 == 1 and in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR8 CR0 ;;
vector_loop:
    SET LR6 LR13 ; SET LR7 LR14 ;;
{% for i in range(4) %}
    SET LR4 LR13 ; SET LR5 LR14 ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
{% for j in range(4) %}
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.RESHAPE LRD4 LRD6 0{% if j == 0 %} ; INC LR1 1{% endif %} ;;
{% if i == 3 and j == 3 %}    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{cr.vectorlimit}} vector_loop ;;
{% endif %}
{% if j < 3 %}    ADDBI LRD4 8 ; ADDBI LRD6 8 ;;
{% elif i < 3 %}    ADDBI LRD6 8 ;;
{% endif %}
{% endfor %}
{% endfor %}
{% set padrows = ((in0_d1 + 15) // 16) * ((16 * in0_d2 + 127) // 128) - ((in0_d1 * in0_d2 + 127) // 128) %}
{% if padrows > 0 %}
    SET LR8 CR0 ;;
vector_pad:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{cr.padlimit}} vector_pad ;;
{% endif %}
    HALT ;;
{% else %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR8 CR0 ; SET LR9 CR0 ;;
    DEC LR9 1 ; SET LR11 CR0 ;;
    INC LR11 127 ;;
rows:
    SET LR5 CR0 ; SET LR6 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
items:
    MULT.EE LR5 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR9 {{cr.one}}.L ; INC LR9 1 ;;
    INC LR5 1 ; INC LR6 1 ; BLT.S LR9 LR11 partial ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
partial:
    BLT.S LR5 {{cr.thirtytwo}} lane_ok ;;
    SET LR5 CR0 ; INC LR1 1 ;;
    BGE.S LR6 {{cr.items}} lane_ok ;;
    LD.MULT R0 LR1 {{cr.in0}} ;;
lane_ok:
    BLT.S LR6 {{cr.items}} items ;;
{% if in0_d2 % 32 %}
    INC LR1 1 ;;
{% endif %}
    INC LR8 1 ; BLT.S LR8 {{cr.rows}} rows ;;
{% if (in0_d1 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
{% set padrows = ((in0_d1 + 15) // 16) * ((16 * in0_d2 + 127) // 128) - ((in0_d1 * in0_d2 + 127) // 128) %}
{% if padrows > 0 %}
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; SET LR8 CR0 ;;
pad:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.empty}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{cr.padlimit}} pad ;;
{% endif %}
    HALT ;;
{% endif %}
