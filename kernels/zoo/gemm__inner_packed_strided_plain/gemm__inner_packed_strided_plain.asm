{# Output channels on the lanes: one weight row (128 channels of one k) per word, times one x element
   broadcast from R0. Per tile of 128 channels: a bias word, then one 64-word loop per head.
   An LR read in the same word as its INC sees the incremented value, so counters start one less. #}
    SET LR0 CR0 ; SET LR4 CR0 ; SET LR5 CR0 ;;
    SET LR14 CR0 ; SET LR9 CR0 ;;
    INC LR14 {{ tiles - 1 }} ; DEC LR4 1 ;;
    LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ;;
tile:
    MULT.RC.VE LR0 CR1 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD.FIRST ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; SET LR9 CR0 ;;
    DEC LR9 1 ;;
{% for h in range(heads) %}
    LD.MULT R0 LR9 {{ cr.in0 }} ; INC LR9 1 ; SET LR8 CR0 ;;
    DEC LR8 1 ;;
kloop_{{ h }}:
    MULT.RC.VE LR0 LR8 0 LR0 {{ cr.full }}.L {{ cr.qf_in0 }}.L ; ACC.ADD ; LD.MULT.CYCLIC LR4 {{ cr.w }} LR0 ; INC LR4 1 ; INC LR8 1 ; BLT.S LR8 {{ cr.kstop }} kloop_{{ h }} ;;
{% endfor %}
    ACTIVATE.QUANTIZE {{ act_out0 | default('identity') }} {{ cr.full }}.L {{ cr.qf_out0 }}.L {{ cr.out0 }} LR5 ;;
    INC LR5 1 ; DEC LR14 1 ; BNE LR14 CR0 tile ;;
    HALT ;;
