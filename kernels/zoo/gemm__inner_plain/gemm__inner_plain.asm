{# First draft: output-channel vectors, three weight digits per input. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR8 LR14 ; SET LR6 CR0 ; DEC LR5 1 ;;
    DEC LR6 1 ;;
row:
    SET LR4 CR0 ; SET LR11 {{ cr.tiles }} ;;
    DEC LR4 1 ;;
tile:
    MULT.EE LR0 CR0 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; SET LR2 LR6 ;;
{% for j in range((k + 127) // 128) %}
    LD.MULT R0 LR2 {{ cr.in0 }} ; INC LR2 1 ; SET LR3 CR0 ; SET LR9 CR0 ;;
    INC LR9 {{ [128, k - 128*j] | min - 1 }} ;;
lane_{{ j }}:
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; BLT.S LR3 LR9 next_{{ j }} ;;
    B done_{{ j }} ;;
next_{{ j }}:
    INC LR3 1 ; B lane_{{ j }} ;;
done_{{ j }}:
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ; INC LR5 1 ;;
    LD.MULT R0 LR5 {{ cr.out0 }} ;;
    MULT.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; ACC.SUB ;;
    ACTIVATE.QUANTIZE identity {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.residual }} LR0 ; DEC LR11 1 ; BNE LR11 CR1 tile ;;
    SET LR6 LR2 ; DEC LR8 1 ; BNE LR8 CR1 row ;;
{% for h in range(in1_d1) %}
{% set rep = 0 %}
    SET LR3 CR0 ; SET LR5 CR0 ; SET LR11 CR0 ;;
    INC LR11 {{ in1_d3 - 1 }} ;;
{% for x in range(((h * (out1_d1 // in1_d1) + rep) * out1_d3 * ((out1_d2 + 127) // 128)) // 127) %}
    INC LR5 127 ;;
{% endfor %}
    INC LR5 {{ ((h * (out1_d1 // in1_d1) + rep) * out1_d3 * ((out1_d2 + 127) // 128)) % 127 }} ;;
    DEC LR5 1 ;;
channel_{{ h }}_{{ rep }}:
    SET LR2 CR0 ;;
    INC LR2 {{ h }} ;;
{% for chunk in range((in1_d2 + 127) // 128) %}
    SET LR4 CR0 ; SET LR8 CR0 ; LD.MULT R0 LR2 {{ cr.in1 }} ;;
    DEC LR4 1 ;;
    INC LR8 {{ [128, in1_d2 - chunk * 128] | min - 2 }} ;;
gather_{{ h }}_{{ rep }}_{{ chunk }}:
    MULT.EE LR3 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in1 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; LD.MULT R0 LR2 {{ cr.in1 }} ; INC LR2 {{ in1_d1 }} ; INC LR4 1 ; BLT.S LR4 LR8 gather_{{ h }}_{{ rep }}_{{ chunk }} ;;
{% if chunk == (in1_d2 + 127) // 128 - 1 %}
    SET LR9 CR0 ; SET LR10 LR3 ;;
    INC LR9 {{ (n - 1) // 128 }} ; LD.MULT R0 LR9 {{ cr.out0 }} ;;
    INC LR10 {{ h * 64 }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM.FIRST LR4 {{ cr.one }}.L ; INC LR4 1 ;;
    LD.MULT R0 LR0 {{ cr.residual }} ;;
    MULT.EE LR10 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_out0 }}.L ; AGG.SUM LR4 {{ cr.one }}.L ;;
{% endif %}
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR5 ; INC LR5 1 ;;
    SET LR9 LR5 ;;
{% for r in range(1, out1_d1 // in1_d1) %}
{% for x in range((out1_d3 * ((out1_d2 + 127) // 128)) // 127) %}
    INC LR9 127 ;;
{% endfor %}
    INC LR9 {{ (out1_d3 * ((out1_d2 + 127) // 128)) % 127 }} ;;
    ACTIVATE.QUANTIZE {{ act_out1 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out1 }}.L {{ cr.out1 }} LR9 ;;
{% endfor %}
{% endfor %}
    INC LR3 1 ; BLT.S LR3 LR11 channel_{{ h }}_{{ rep }} ;;
{% endfor %}
    HALT ;;
