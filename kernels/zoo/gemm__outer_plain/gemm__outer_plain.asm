{% set chunks = (s0_k + 127) // 128 %}
{% set pack = 128 // out0_d1 %}
{% set last = (out0_d3 - 1) % pack + 1 %}
    SET LR0 CR0 ; SET LR2 CR0 ; SET LR6 CR0 ;;
    SET LR11 {{cr.groups}} ; SET LR12 {{cr.rows}} ;;
{% for reg in ['LR7', 'LR8', 'LR9', 'LR14'][:chunks] %}
    SET {{reg}} CR0 ;;
{% for j in range(loop.index0) %}    INC {{reg}} 128 ;;
{% endfor %}{% endfor %}
row:
    LD.MULT R0 LR0 {{cr.w}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; ACC.ADD.FIRST ; LD.MULT R0 LR6 {{cr.in1}} ;;
    MULT.VE LR0 CR1 0 LR0 {{cr.full}}.L {{cr.qf_in1}}.L ; ACC.ADD ; SET LR3 CR0 ; SET LR4 CR0 ;;
channel:
{% for reg in ['LR7', 'LR8', 'LR9', 'LR14'][:chunks] %}
    INC LR3 1 ; LD.MULT.CYCLIC LR3 {{cr.w}} {{reg}} ;;
{% endfor %}
    SET LR5 LR2 ; SET LR1 LR4 ; SET LR10 CR0 ;;
slot:
    LD.MULT R0 LR5 {{cr.in0}} ;;
{% for reg in ['LR7', 'LR8', 'LR9', 'LR14'][:chunks] %}
    MULT.RC.VV {{reg}} R0 0 LR0 {{cr.full}}.L {{cr.qf_in0}}.L ; AGG.SUM LR1 {{cr.full}}.L ; INC LR5 1 {% if not loop.last %}; LD.MULT R0 LR5 {{cr.in0}}{% endif %} ;;
{% endfor %}
    INC LR10 1 ; ADD LR1 LR1 {{cr.s0_n}} ;;
{% if last != pack %}
    BEQ LR11 CR1 tail_limit ;;
{% endif %}
    BLT.S LR10 {{cr.pack}} slot_more ;; B slot_done ;;
{% if last != pack %}
tail_limit:
    SET LR13 CR0 ;; INC LR13 {{last}} ;;
    BLT.S LR10 LR13 slot_more ;; B slot_done ;;
{% endif %}
slot_more:
    B slot ;;
slot_done:
    INC LR4 1 ;; BLT.S LR4 {{cr.s0_n}} channel ;;
{% if last != pack %}
    BEQ LR11 CR1 store_tail ;;
{% endif %}
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.active}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR2 {{pack * chunks}} ; B next ;;
{% if last != pack %}
store_tail:
    ACTIVATE.QUANTIZE {{act_out0 | default('identity')}} {{cr.tail}}.L {{cr.qf_out0}}.L {{cr.out0}} LR6 ;;
    INC LR2 {{last * chunks}} ;;
{% endif %}
next:
    INC LR6 1 ; DEC LR12 1 ; DEC LR11 1 ;;
    BNE LR11 CR0 continue_row ;; SET LR11 {{cr.groups}} ;;
continue_row:
    BNE LR12 CR0 row ;;
    HALT ;;
