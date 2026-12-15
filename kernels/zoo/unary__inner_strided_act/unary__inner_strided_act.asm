{# Read the input rows in place; select one lane per row into the output. #}
{% set seg = [in0_d1, 128] | min %}
{% set group = 128 // seg %}
    SET LR0 CR0 ; SET LR5 CR0 ; SET LR9 CR0 ;;
    SET LR12 CR0 ; DEC LR5 1 ;;
batch:
    SET LR8 CR0 ; SET LR2 LR12 ;;
chunk:
    SET LR1 CR0 ; SET LR7 CR0 ;;
xgroup:
    SET LR6 CR0 ; SET LR10 LR2 ;;
ychunk:
    SET LR4 CR0 ; SET LR11 {{ cr.seg_last }} ;;
    DEC LR4 1 ;;
{% for p in range(group) %}
    SET LR3 LR10 ; LD.MULT R0 LR10 {{ cr.in0 }} ;;
{% if seg <= 32 %}
{% for i in range(seg) %}
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.chunks }} ; LD.MULT R0 LR3 {{ cr.in0 }} ;;
{% endfor %}
{% else %}
scalar_{{ p }}:
    MULT.EE LR1 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ; ADD LR3 LR3 {{ cr.chunks }} ; LD.MULT R0 LR3 {{ cr.in0 }} ; BLT.S LR4 LR11 scalar_{{ p }} ;;
{% endif %}
{% if group > 1 %}
    INC LR1 1 ;;
{% endif %}
{% if not loop.last %}
    ADD LR11 LR11 {{ cr.seg_last }} ;;
    INC LR11 2 ;;
{% endif %}
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    ADD LR10 LR10 {{ cr.ystep }} ; INC LR6 1 ; BLT.S LR6 {{ cr.ychunks_last }} ychunk ;;
{% if group == 1 %}
    INC LR1 1 ;;
{% endif %}
    INC LR7 1 ; BLT.S LR7 {{ cr.xgroups_last }} xgroup ;;
    INC LR2 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.chunks_last }} chunk ;;
    ADD LR12 LR12 {{ cr.plane }} ; INC LR9 1 ; BLT.S LR9 {{ cr.batch_last }} batch ;;
    HALT ;;
