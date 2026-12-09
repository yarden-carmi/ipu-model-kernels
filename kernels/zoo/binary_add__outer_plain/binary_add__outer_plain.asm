    INC LR13 125 ; INC LR14 127 ;;
{% for group in range(3) %}
{% for block in range(2) %}
    SET LR6 CR0 ;;
col_{{ group }}_{{ block }}:
    SET LR2 CR0 ; SET LR3 CR0 ; SET LR8 CR0 ;;
    SET LR5 {{ cr.width if block else 'CR0' }} ;;
{% if group %}
    INC LR5 {{ group }} ;;
{% endif %}
    LD.MULT R0 LR5 {{ cr.in1 }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; INC LR5 3 ; LD.MULT R0 LR5 {{ cr.in1 }} ;;
gather_{{ group }}_{{ block }}:
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 1 ; INC LR5 3 ; LD.MULT R0 LR5 {{ cr.in1 }} ; INC LR8 1 ; BLT.S LR8 LR13 gather_{{ group }}_{{ block }} ;;
    MULT.EE LR6 CR1 0 LR0 CR15.L {{ cr.qf_in1 }}.L ; ACC.RESHAPE LRD0 LRD2 0 ; ADDBI LRD2 1 ; LD.MULT R0 LR9 {{ cr.in0 }} ;;
    MULT.VE LR0 CR1 0 LR0 CR15.L {{ cr.qf_in0 }}.L ; ACC.ADD ;;
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} CR15.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR11 ; SET LR11 LR9 ; INC LR9 2 ; INC LR6 1 ; BLT.S LR6 LR14 col_{{ group }}_{{ block }} ;;
{% if block == 0 %}
    DEC LR9 255 ;;
{% else %}
    DEC LR9 1 ;;
{% endif %}
{% endfor %}
{% endfor %}
    HALT ;;
