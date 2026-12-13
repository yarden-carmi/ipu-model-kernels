{# Each packed pair of output rows gathers two rows from the strided view. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR12 CR0 ;;
channel:
    SET LR4 LR3 ; SET LR10 CR0 ;;
pair:
    SET LR6 CR0 ;;
    DEC LR6 1 ;;
{% for slot in range(2) %}
    SET LR8 LR4 ; SET LR5 CR0 ;;
{% if in0_d1 <= 32 %}
{% for i in range(in0_d1 - 1) %}
    BLT.S LR8 {{cr.height}} normdone{{slot}} ;;
    SUB LR8 LR8 {{cr.height}} ; ADD LR5 LR5 {{cr.plane}} ;;
{% endfor %}
{% else %}
normalize{{slot}}:
    BLT.S LR8 {{cr.height}} normdone{{slot}} ;;
    SUB LR8 LR8 {{cr.height}} ; ADD LR5 LR5 {{cr.plane}} ; BEQ CR0 CR0 normalize{{slot}} ;;
{% endif %}
normdone{{slot}}:
    SET LR8 LR8 ;;
chunk{{slot}}:
    BLT.S LR8 {{cr.lanes}} chunkdone{{slot}} ;;
    SUB LR8 LR8 {{cr.lanes}} ; INC LR5 1 ; BEQ CR0 CR0 chunk{{slot}} ;;
chunkdone{{slot}}:
    SET LR7 LR5 ; SET LR9 CR0 ; LD.MULT R0 LR7 {{cr.in0}} ;;
col{{slot}}:
    MULT.EE LR8 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR6 {{cr.one}}.L ; INC LR6 1 ; LD.MULT R0 LR7 {{cr.in1}} ;;
    MULT.EE LR8 CR1 0 LR0 {{cr.one}}.L {{cr.qf_in1}}.L ; AGG.SUM LR6 {{cr.one}}.L ; ADD LR7 LR7 {{cr.stride}} ; INC LR9 1 ; LD.MULT R0 LR7 {{cr.in0}} ; BLT.S LR9 {{cr.widthlast}} col{{slot}} ;;
    ADD LR4 LR4 {{cr.channels}} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ;;
{% for repeat in range(1, out0_d1 // in0_d1) %}
    ADD LR13 LR2 LR1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR13 ;;
{% if repeat + 1 < out0_d1 // in0_d1 %}
    ADD LR2 LR2 LR1 ;;
{% endif %}
{% endfor %}
{% if out0_d1 // in0_d1 > 2 %}
{% for repeat in range(2, out0_d1 // in0_d1) %}
    SUB LR2 LR2 LR1 ;;
{% endfor %}
{% endif %}
    INC LR2 1 ; INC LR10 1 ; BLT.S LR10 LR14 pair ;;
    ADD LR2 LR2 LR11 ; INC LR3 1 ; INC LR12 1 ; BLT.S LR12 LR15 channel ;;
    HALT ;;
