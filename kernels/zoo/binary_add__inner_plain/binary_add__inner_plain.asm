{% set nch = (inner + 127) // 128 %}
{% set rows = numel // inner %}
{% macro block(m, tag) %}
        ADD LR1 LR5 CR0 ; ADD LR6 LR5 {{ cr.pen }} ;;
        LD.MULT R0 LR1 {{ cr.in0 }} ;;
{% if rows > 1 %}
    loop{{ tag }}:
        MULT.VE LR0 CR1 0 LR0 {{ m }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.in1 }} ; ADD LR4 LR1 CR0 ;;
        MULT.VE LR2 CR1 0 LR0 {{ m }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ m }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR4 ; LD.MULT R0 LR1 {{ cr.in0 }} ; ADD LR1 LR1 {{ cr.nch }} ; BLT.S LR1 LR6 loop{{ tag }} ;;
{% endif %}
    final{{ tag }}:
        MULT.VE LR0 CR1 0 LR0 {{ m }} {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT R1 LR5 {{ cr.in1 }} ;;
        MULT.VE LR2 CR1 0 LR0 {{ m }} {{ cr.qf_in1 }}.L ; ACC.ADD ; ACTIVATE.QUANTIZE identity {{ m }} {{ cr.qf_out0 }}.L {{ cr.out0 }} LR1 ;;
{% endmacro %}
        SET LR0 CR0 ; SET LR2 CR0 ; SET LR5 CR0 ;;
        INC LR2 128 ;;
{% if nch > 1 %}
    blkA:
{{ block('CR15.L', 'a') }}
        INC LR5 1 ;;
        BLT.S LR5 {{ cr.nblk }} blkA ;;
{% endif %}
{{ block(cr.tail ~ '.L', 'b') }}
        HALT ;;
