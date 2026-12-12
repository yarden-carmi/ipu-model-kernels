{# Create a row of ones from exp2(0), then use a CR scalar for the addend. #}
    SET LR0 CR0 ; LD.MULT R0 LR0 {{ cr.in0 }} ;;
    LD.LUT 0 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 1 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 2 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 3 {{ cr.lut_exp2 }} LR0 ;;
    INC LR0 1 ; LD.LUT 4 {{ cr.lut_exp2 }} LR0 ;;
    SET LR0 CR0 ; MULT.VE LR0 CR0 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; ACTIVATE.QUANTIZE exp2 CR15.L {{ cr.qf_in0 }}.L {{ cr.one }} LR0 ;;
    LD.MULT R1 LR0 {{ cr.one }} ; SET LR1 CR0 ; SET LR2 CR0 ; SET LR3 CR0 ;;
    SET LR6 CR0 ;;
    INC LR6 128 ;;
group:
{% for j in range((2 * in0_d3 + 127) // 128) %}
{% for b in range(([128, 2 * in0_d3 - j*128] | min) // 8) %}
{% set pos = j*128 + b*8 %}
{% set source = (pos // in0_d3) * ((in0_d3 + 127)//128) + (pos % in0_d3)//128 %}
{% set lane = (pos % in0_d3) % 128 %}
    SET LR4 LR1 ; SET LR8 {{ cr.seq0 }} ; SET LR9 {{ cr.seq1 }} ;;
    INC LR4 {{ source }} ; LD.MULT R0 LR4 {{ cr.in0 }} ; SET LR10 {{ cr.seq0 }} ; SET LR11 {{ cr.seq1 }} ;;
    ADDBI LRD8 {{ lane }} ; ADDBI LRD10 {{ b*8 }} ; MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD8 LRD10 0 ;;
{% endfor %}
    MULT.VE LR6 {{ cr.three }} 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.tail if j == (2 * in0_d3 + 127)//128 - 1 else 'CR15' }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR2 ;;
    INC LR2 1 ;;
{% endfor %}
    INC LR1 {{ 2*((in0_d3+127)//128) }} ; INC LR3 1 ; BLT.S LR3 {{ cr.groups }} group ;;
    HALT ;;
