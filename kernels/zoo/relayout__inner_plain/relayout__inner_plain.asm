{# Gather logical rows directly into each packed output group. #}
{% macro gather(count, label) %}
    SET LR3 CR0 ; LD.MULT R0 LR1 {{cr.in0}} ;;
{{label}}:
    MULT.EE LR3 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM.FIRST LR4 {{cr.one}}.L ;;
    INC LR3 1 ; INC LR4 1 ; BLT.S LR4 LR11 {{label}}_notfull ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.full}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR8 1 ;;
    SET LR4 CR0 ; MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
{{label}}_notfull:
    BLT.S LR3 {{count}} {{label}} ;;
    INC LR1 1 ;;
{% endmacro %}
    SET LR0 CR0 ; SET LR1 CR0 ; SET LR2 CR0 ;;
    SET LR5 CR0 ; SET LR6 CR0 ; DEC LR2 1 ;;
    SET LR11 CR0 ;;
    INC LR11 127 ;;
plane:
    SET LR5 CR0 ;;
group:
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR4 CR0 ;;
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
row:
{% if in0_d3 // 128 > 0 %}
    SET LR9 CR0 ;;
fullchunk:
    {{ gather(cr.lanes, 'full_gather') }}
    INC LR9 1 ;;
    BLT.S LR9 {{cr.fullchunks}} fullchunk ;;
{% endif %}
{% if in0_d3 % 128 %}
    {{ gather(cr.remainder, 'tail_gather') }}
{% endif %}
    INC LR5 1 ; INC LR7 1 ;;
    BLT.S LR5 {{cr.height_count}} more_rows ;;
    SET LR10 CR1 ;;
    BEQ CR0 CR0 finish_group ;;
more_rows:
    SET LR10 CR0 ;;
    BLT.S LR7 {{cr.pack}} row ;;
finish_group:
    BLT.S CR0 LR4 partial ;;
    BEQ CR0 CR0 padding ;;
partial:
    BLT.S CR0 LR10 partial_last ;;
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.partial_masks}}.L {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR8 1 ;;
    BEQ CR0 CR0 padding ;;
partial_last:
    INC LR2 1 ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.partial_masks}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR8 1 ;;
padding:
    MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ;;
pad_loop:
    BLT.S LR8 {{cr.grouprows}} pad_store ;;
    BLT.S CR0 LR10 next_plane ;;
    BEQ CR0 CR0 group ;;
pad_store:
    INC LR2 1 ; MULT.EE LR0 CR0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.one}}.H {{cr.qf_out0}}.L {{cr.out0}} LR2 ; INC LR8 1 ;;
    BEQ CR0 CR0 pad_loop ;;
next_plane:
    INC LR6 1 ;;
    BLT.S LR6 {{cr.nplanes}} plane ;;
    HALT ;;
