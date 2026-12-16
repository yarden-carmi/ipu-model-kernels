{# out0[h,d,0] = in3[h,d]; out0[h,d,1] = in2[h,d] + in0[1 + 64h + 2d] * in1[d]
   out0 row 2h   <- in3 row h
   out0 row 2h+1 <- stage 1: in0 gathered (offset 1 + 64h, stride 2) * in1, stored (e2)
                    stage 2: out0 row 2h+1 <- in2 row h + out0 row 2h+1 #}
{% set stride = 2 %}
    SET LR5 CR0 ; SET LR13 CR0 ;;
    DEC LR1 1 ;;
{% for h in range(out0_d1) %}
{% set start = 1 + h * 64 %}
    SET LR12 CR0 ;;
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR6 CR0 ;;
    SET LR7 CR0 ; SET LR8 CR0 ; SET LR9 CR0 ;;
{% if start // 128 %}    INC LR0 {{ start // 128 }} ;;
{% endif %}    ADDBI LRD6 {{ start % 128 }} ;;
    LD.MULT.CYCLIC LR0 {{ cr.in0 }} LR5 ; SET LR3 CR0 ;;
    LD.MULT R0 LR12 {{ cr.in1 }} ; INC LR3 {{ out0_d3 }} ;;
h_{{ h }}:
    MULT.RC.VE LR5 LR4 0 LR5 {{ cr.one }}.L {{ cr.qf_in0 }}.L ; ACC.RESHAPE LRD6 LRD8 7 ; DEC LR3 1 ;;
    INC LR4 1 ; ADDBI LRD6 {{ stride }} ; ADDBI LRD8 1 ; BGT.S LR3 CR0 h_{{ h }} ;;
    SET LR1 CR0 ; SET LR2 CR0 ;;
    INC LR1 {{ 2 * h + 1 }}{% if h %} ; INC LR2 {{ h }}{% endif %} ;;
    ACTIVATE.QUANTIZE identity {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    LD.MULT R0 LR2 {{ cr.in2 }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.pack_tail }}.L {{ cr.qf_in2 }}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR1 {{ cr.out0 }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE identity {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
    LD.MULT R0 LR2 {{ cr.in3 }} ;;
    MULT.VE LR13 CR1 0 LR13 {{ cr.pack_tail }}.L {{ cr.qf_in3 }}.L ; ACC.ADD.FIRST ; SET LR1 CR0 ;;
    INC LR1 {{ 2 * h }} ;;
    ACTIVATE.QUANTIZE identity {{ cr.pack_tail }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endfor %}
    HALT ;;
