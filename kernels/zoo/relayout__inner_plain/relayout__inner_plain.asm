{# The aligned case is a row copy, with padding at the end of each batch. #}
{% if in0_d2 % 128 == 0 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR3 CR0 ; SET LR4 CR0 ; DEC LR2 1 ;;
batch_copy:
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
copy:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR3 1 ; BLT.S LR3 {{cr.rows}} copy ;;
{% if in0_d1 % 16 %}
    SET LR5 CR0 ;;
copy_padding:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{cr.singleskip}} copy_padding ;;
{% endif %}
    SET LR3 CR0 ; INC LR4 1 ; BLT.S LR4 {{cr.batches}} batch_copy ;;
{% elif in0_d1 == 1 %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR4 CR0 ;;
single_batch:
{% if in0_d2 // 128 %}
    SET LR7 CR0 ;;
    LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ;;
single_full:
    MULT.RC.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR1 {{cr.in0}} LR0 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR1 1 ; INC LR2 1 ; INC LR7 1 ; BLT.S LR7 {{cr.fullchunks}} single_full ;;
{% endif %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.oddds}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; INC LR1 1 ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.oddds}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
    SET LR5 CR0 ;;
single_padding:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} CR0.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; INC LR5 1 ; BLT.S LR5 {{cr.groupstride}} single_padding ;;
    INC LR4 1 ; BLT.S LR4 {{cr.batches}} single_batch ;;
{% else %}
{# Pack scalar lanes directly, including the final incomplete group. #}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    DEC LR2 1 ; SET LR10 CR0 ; SET LR12 CR0 ;;
    INC LR10 128 ; SET LR11 CR0 ;;
    INC LR11 127 ;;
batch:
    SET LR9 CR0 ;;
group:
    SET LR5 CR0 ;;
    DEC LR5 1 ;;
{% for slot in range(16) %}
    SET LR4 CR0 ; SET LR6 CR0 ;;
{% if in0_d1 % 16 and slot >= in0_d1 % 16 %}
    BEQ LR9 {{cr.groups}} zero_element_{{slot}} ;;
{% endif %}
    LD.MULT R0 LR1 {{cr.in0}} ;;
element_{{slot}}:
    MULT.EE LR4 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ;;
    INC LR4 1 ;;
    BLT.S LR4 LR10 lane_{{slot}} ;;
    SET LR4 CR0 ; INC LR1 1 ; LD.MULT R0 LR1 {{cr.in0}} ;;
lane_{{slot}}:
    BLT.S LR5 LR11 out_{{slot}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
out_{{slot}}:
    BLT.S LR6 {{cr.elements}} element_{{slot}} ;;
    INC LR1 1 ;;
{% if in0_d1 % 16 and slot >= in0_d1 % 16 %}
    BEQ CR0 CR0 next_{{slot}} ;;
zero_element_{{slot}}:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR5 {{cr.one}}.L ; INC LR5 1 ; INC LR6 1 ;;
    BLT.S LR5 LR11 zero_out_{{slot}} ;;
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ; SET LR5 CR0 ;;
    DEC LR5 1 ;;
zero_out_{{slot}}:
    BLT.S LR6 {{cr.elements}} zero_element_{{slot}} ;;
next_{{slot}}:
{% endif %}
{% endfor %}
{% if (16 * in0_d2) % 128 %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR2 1 ;;
{% endif %}
    INC LR9 1 ; BLT.S LR9 {{cr.groups}} group ;;
    INC LR12 1 ; BLT.S LR12 {{cr.batches}} batch ;;
{% endif %}
    HALT ;;
