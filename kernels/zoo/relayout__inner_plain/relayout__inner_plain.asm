{% if in0_d3 % 128 == 0 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; SET LR13 CR0 ; DEC LR2 1 ;;
vec_batch:
    SET LR12 CR0 ;;
vec_height:
    SET LR8 LR10 ; SET LR9 CR0 ;;
vec_group:
{% for slot in range(4) %}
    SET LR3 LR8 ; SET LR7 CR0 ;;
vec_row_{{slot}}:
{% if in0_d1 % 4 and slot >= in0_d1 % 4 %}
    BEQ LR9 {{cr.groups}} vec_zero_{{slot}} ;;
{% endif %}
    LD.MULT R0 LR3 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if in0_d1 % 4 and slot >= in0_d1 % 4 %}
    BEQ CR0 CR0 vec_next_{{slot}} ;;
vec_zero_{{slot}}:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
vec_next_{{slot}}:
{% endif %}
    INC LR3 1 ; INC LR7 1 ;;
    BLT.S LR7 {{cr.widthrows}} vec_row_{{slot}} ;;
    ADD LR8 LR8 {{cr.plane}} ;;
{% endfor %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} vec_group ;;
    ADD LR10 LR10 {{cr.widthrows}} ; INC LR12 1 ; BLT.S LR12 {{cr.heights}} vec_height ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR13 1 ;;
    SET LR10 LR11 ;;
    BLT.S LR13 LR15 vec_batch ;;
    HALT ;;
{% else %}
{# Walk packed output groups; each slot reads a channel plane in place. #}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR10 CR0 ;;
    SET LR11 CR0 ; DEC LR2 1 ; SET LR14 CR0 ;;
    SET LR13 CR0 ;;
    INC LR14 128 ;;
batch:
    SET LR12 CR0 ;;
height:
    SET LR8 LR10 ; SET LR9 CR0 ;;
group:
    SET LR3 LR8 ; SET LR5 CR0 ; SET LR4 CR0 ;;
{% for slot in range(4) %}
    SET LR6 CR0 ; SET LR7 CR0 ; LD.MULT R0 LR3 {{cr.in0}} ;;
element_{{slot}}:
{% if in0_d1 % 4 and slot >= in0_d1 % 4 %}
    BEQ LR9 {{cr.groups}} zero_{{slot}} ;;
{% endif %}
    MULT.EE LR6 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
{% if in0_d1 % 4 and slot >= in0_d1 % 4 %}
    BEQ CR0 CR0 next_{{slot}} ;;
zero_{{slot}}:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ;;
next_{{slot}}:
{% endif %}
    INC LR5 1 ; INC LR6 1 ; INC LR7 1 ;;
    BLT.S LR5 LR14 out_ok_{{slot}} ;;
{% if in0_d1 % 4 %}
    BNE LR9 {{cr.groups}} full_store_{{slot}} ;;
    BLT.S LR4 LR1 full_store_{{slot}} ;;
    BEQ LR4 LR1 partial_store_{{slot}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    BEQ CR0 CR0 stored_{{slot}} ;;
partial_store_{{slot}}:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    BEQ CR0 CR0 stored_{{slot}} ;;
full_store_{{slot}}:
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if in0_d1 % 4 %}
stored_{{slot}}:
{% endif %}
    SET LR5 CR0 ; INC LR4 1 ;;
out_ok_{{slot}}:
    BLT.S LR6 LR14 lane_ok_{{slot}} ;;
    SET LR6 CR0 ; INC LR3 1 ;;
    LD.MULT R0 LR3 {{cr.in0}} ;;
lane_ok_{{slot}}:
    BLT.S LR7 {{cr.width}} element_{{slot}} ;;
{% if slot < 3 %}
    ADD LR8 LR8 {{cr.plane}} ;;
    SET LR3 LR8 ;;
{% endif %}
{% endfor %}
{% if (4 * in0_d3) % 128 or (in0_d1 % 4 and ((in0_d1 % 4) * in0_d3) % 128) %}
    BEQ LR5 CR0 no_tail ;;
{% if in0_d1 % 4 and ((in0_d1 % 4) * in0_d3) % 128 %}
    BEQ LR9 {{cr.groups}} last_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% if in0_d1 % 4 and ((in0_d1 % 4) * in0_d3) % 128 %}
    BEQ CR0 CR0 no_tail ;;
last_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
no_tail:
{% endif %}
    ADD LR8 LR8 {{cr.plane}} ; INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
    ADD LR10 LR10 {{cr.widthrows}} ; INC LR12 1 ; BLT.S LR12 {{cr.heights}} height ;;
    ADD LR11 LR11 {{cr.batchstep}} ; INC LR13 1 ;;
    SET LR10 LR11 ;;
    BLT.S LR13 LR15 batch ;;
    HALT ;;
{% endif %}
