    SET LR0 CR0 ; SET LR5 CR0 ; SET LR1 CR0 ;;
batch:
    SET LR6 {{ cr.n }} ; SET LR4 CR0 ;;
channel:
    SET LR7 {{ cr.spatial }} ; SET LR8 LR5 ; SET LR12 LR1 ;;
    SET LR15 CR0 ;;
{% for i in range(((out0_d3 + 127) // 128 + 254) // 255) %}
    INC LR15 {{ [255, (out0_d3 + 127) // 128 - 255 * i] | min }} ;;
{% endfor %}
pixel:
    SUB LR2 LR8 {{ cr.spatial }} ; SET LR9 LR4 ; SET LR3 CR0 ;;
    LD.MULT R0 LR9 {{ cr.w }} ; SET LR14 LR9 ;;
    INC LR14 1 ; LD.MULT R1 LR14 {{ cr.w }} ;;
    MULT.EE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.spatial }} ;;
    SET LR13 CR0 ;; 
    INC LR13 128 ; MULT.EE LR13 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    SET LR11 {{ cr.k }} ;;
tap:
    BNE LR3 {{ cr.limit }} multiply ;;
    INC LR9 2 ; SET LR3 CR0 ;;
    DEC LR3 1 ;;
    LD.MULT R0 LR9 {{ cr.w }} ; SET LR14 LR9 ;;
    INC LR14 1 ; LD.MULT R1 LR14 {{ cr.w }} ;;
multiply:
    DEC LR11 1 ; BEQ LR11 CR0 last_tap ;;
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR13 LR3 ; INC LR3 1 ;;
    INC LR13 129 ; MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR2 {{ cr.in0 }} LR0 ; ADD LR2 LR2 {{ cr.spatial }} ; B tap ;;
last_tap:
    MULT.RC.VE LR0 LR3 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; SET LR13 LR3 ; INC LR3 1 ;;
    INC LR13 129 ; MULT.RC.VE LR0 LR13 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ; DEC LR15 1 ;;
    INC LR12 1 ; INC LR8 1 ; DEC LR7 1 ;;
    BNE LR15 CR0 next_pixel ;;
{% if 2 * ((out0_d3 + 255) // 256) > (out0_d3 + 127) // 128 %}
    ACTIVATE.QUANTIZE {{ act_out0 }} {{ cr.full }}.H {{ cr.qf_out0 }}.L {{ cr.out0 }} LR12 ;;
{% endif %}
    ADD LR12 LR12 {{ cr.rowjump }} ; SET LR15 CR0 ;;
{% for i in range(((out0_d3 + 127) // 128 + 254) // 255) %}
    INC LR15 {{ [255, (out0_d3 + 127) // 128 - 255 * i] | min }} ;;
{% endfor %}
next_pixel:
    BNE LR7 CR0 pixel ;;
    ADD LR4 LR4 {{ cr.wrows }} ; DEC LR6 1 ;;
{% for i in range((2 * ((out0_d3 + 255) // 256) + 254) // 255) %}
    INC LR1 {{ [255, 2 * ((out0_d3 + 255) // 256) - 255 * i] | min }} ;;
{% endfor %}
    BNE LR6 CR0 channel ;;
    ADD LR5 LR5 {{ cr.batchstep }} ; SET LR1 LR12 ; DEC LR10 1 ;;
{% for i in range((2 * ((out0_d3 + 255) // 256) + 254) // 255) %}
    INC LR1 {{ [255, 2 * ((out0_d3 + 255) // 256) - 255 * i] | min }} ;;
{% endfor %}
    SUB LR1 LR1 {{ cr.rowjump }} ;;
{% for i in range(((out0_d3 + 127) // 128 + 254) // 255) %}
    DEC LR1 {{ [255, (out0_d3 + 127) // 128 - 255 * i] | min }} ;;
{% endfor %}
    BNE LR10 CR0 batch ;;
    HALT ;;
